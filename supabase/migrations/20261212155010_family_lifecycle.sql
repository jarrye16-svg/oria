begin;

-- Keep changing the name available, but make ownership server-managed.
revoke update on public.houses from public, anon, authenticated;
grant update (name) on public.houses to authenticated;
revoke delete on public.houses from public, anon, authenticated;

create function private.leave_family(p_house_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  owner uuid;
  member_role text;
begin
  if actor is null then raise exception 'ORIA_FAMILY_FORBIDDEN'; end if;
  select h.owner_id into owner from public.houses h
    where h.id = p_house_id and exists (
      select 1 from public.house_members m
      where m.house_id = h.id and m.user_id = actor and m.status = 'active'
    ) for update;
  if not found then return; end if;
  if owner = actor then raise exception 'ORIA_FAMILY_OWNER_CANNOT_LEAVE'; end if;

  perform 1 from public.house_members m
    where m.house_id = p_house_id and m.status = 'active'
    order by m.user_id for update;
  select m.role into member_role from public.house_members m
    where m.house_id = p_house_id and m.user_id = actor and m.status = 'active';
  if member_role = 'admin' and not exists (
    select 1 from public.house_members m where m.house_id = p_house_id
      and m.user_id <> actor and m.status = 'active' and m.role = 'admin'
  ) then
    raise exception 'ORIA_FAMILY_LAST_ADMIN';
  end if;
  update public.house_members set status = 'blocked', role = 'member'
    where house_id = p_house_id and user_id = actor and status = 'active';
end;
$$;

create function private.delete_family(p_house_id uuid, p_confirmation text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  family_name text;
begin
  if actor is null then raise exception 'ORIA_FAMILY_FORBIDDEN'; end if;
  select h.name into family_name from public.houses h
    where h.id = p_house_id and h.owner_id = actor
      and exists (
        select 1 from public.house_members m
        where m.house_id = h.id and m.user_id = actor and m.status = 'active'
      )
    for update;
  if not found then raise exception 'ORIA_FAMILY_FORBIDDEN'; end if;
  if pg_catalog.btrim(p_confirmation) is distinct from pg_catalog.btrim(family_name) then
    raise exception 'ORIA_FAMILY_CONFIRMATION';
  end if;
  delete from public.houses where id = p_house_id and owner_id = actor;
end;
$$;

-- A cascade may write dependent rows after the parent is gone. Standalone
-- financial writes still require the household's entitlement and legacy checks.
create or replace function private.require_house_write_access()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_house_id uuid;
begin
  if tg_op = 'DELETE' then v_house_id := old.house_id;
  else v_house_id := new.house_id;
  end if;
  if not (
    pg_catalog.pg_trigger_depth() > 1 and tg_op in ('DELETE', 'UPDATE')
      and not exists (select 1 from public.houses where id = v_house_id)
  ) and not public.house_write_allowed(v_house_id) then
    raise exception 'ORIA_PLAN_REQUIRED'
      using errcode = 'P0001', detail = 'This household is in read-only mode.';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

create or replace function public.guard_legacy_entry_delete()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if pg_catalog.pg_trigger_depth() > 1
     and not exists (select 1 from public.houses where id = old.house_id) then
    return old;
  end if;
  if old.type = 'income' and old.status = 'paid' and old.goal_id is not null
      and not exists (select 1 from public.goal_movements where entry_id = old.id) then
    raise exception 'Esta entrada antiga precisa ser conciliada com o porquinho antes da exclusão';
  end if;
  return old;
end;
$$;

-- SQL-standard bodies bind the private helpers by OID at creation time,
-- so callers need EXECUTE on those helpers but no USAGE on private.
create function public.leave_family(p_house_id uuid)
returns void language sql security invoker set search_path = ''
return private.leave_family(p_house_id);

create function public.delete_family(p_house_id uuid, p_confirmation text)
returns void language sql security invoker set search_path = ''
return private.delete_family(p_house_id, p_confirmation);

revoke execute on function private.leave_family(uuid), private.delete_family(uuid, text),
  public.leave_family(uuid), public.delete_family(uuid, text) from public, anon, authenticated;
grant execute on function private.leave_family(uuid), private.delete_family(uuid, text),
  public.leave_family(uuid), public.delete_family(uuid, text) to authenticated;

notify pgrst, 'reload schema';
commit;

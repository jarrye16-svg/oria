begin;

create function private.transfer_family_and_leave(p_house_id uuid, p_successor uuid, p_confirmation text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  family_name text;
begin
  if actor is null or p_successor is null or p_successor = actor then
    raise exception 'ORIA_FAMILY_FORBIDDEN';
  end if;
  select h.name into family_name from public.houses h
    where h.id = p_house_id and h.owner_id = actor
      and exists (select 1 from public.house_members m
        where m.house_id = h.id and m.user_id = actor and m.status = 'active')
    for update;
  if not found then raise exception 'ORIA_FAMILY_FORBIDDEN'; end if;
  if pg_catalog.btrim(p_confirmation) is distinct from pg_catalog.btrim(family_name) then
    raise exception 'ORIA_FAMILY_CONFIRMATION';
  end if;
  update public.house_members set role = 'admin'
    where house_id = p_house_id and user_id = p_successor and status = 'active';
  if not found then raise exception 'ORIA_FAMILY_SUCCESSOR'; end if;
  update public.houses set owner_id = p_successor where id = p_house_id;
  update public.house_members set status = 'blocked', role = 'member'
    where house_id = p_house_id and user_id = actor;
end;
$$;

-- Auth-user deletion nulls attribution on shared records at FK depth. Allow
-- only this metadata cleanup after the referenced author is gone.
create or replace function private.require_house_write_access()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_house_id uuid;
  before_row jsonb;
  after_row jsonb;
  actor uuid;
begin
  if tg_op = 'DELETE' then v_house_id := old.house_id;
  else v_house_id := new.house_id;
  end if;
  if pg_catalog.pg_trigger_depth() > 1 then
    if tg_op in ('DELETE', 'UPDATE')
       and not exists (select 1 from public.houses where id = v_house_id) then
      if tg_op = 'DELETE' then return old; end if;
      return new;
    end if;
    if tg_op = 'UPDATE' then
      actor := auth.uid();
      before_row := pg_catalog.to_jsonb(old);
      after_row := pg_catalog.to_jsonb(new);
      if actor is not null
        and not exists (select 1 from auth.users where id = actor)
        and (before_row - array['created_by','paid_by']) = (after_row - array['created_by','paid_by'])
        and ((before_row->>'created_by') is not distinct from (after_row->>'created_by')
          or ((before_row->>'created_by') = actor::text and (after_row->>'created_by') is null))
        and ((before_row->>'paid_by') is not distinct from (after_row->>'paid_by')
          or ((before_row->>'paid_by') = actor::text and (after_row->>'paid_by') is null)) then
        return new;
      end if;
    end if;
  end if;
  if not public.house_write_allowed(v_house_id) then
    raise exception 'ORIA_PLAN_REQUIRED'
      using errcode = 'P0001', detail = 'This household is in read-only mode.';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

-- Do not reassign the deleted payer during an auth FK cascade.
create or replace function public.keep_entry_payment_date()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and pg_catalog.pg_trigger_depth() > 1
     and new.paid_by is null and old.paid_by = auth.uid() then
    return new;
  end if;
  if new.status = 'paid' then
    if tg_op = 'UPDATE' and old.status = 'paid' then
      new.paid_at := old.paid_at;
    else
      new.paid_at := coalesce(new.paid_at, now());
    end if;
    new.paid_by := coalesce(new.paid_by, auth.uid());
  else
    new.paid_at := null;
    new.paid_by := null;
  end if;
  return new;
end;
$$;

create or replace function private.notify_other_house_members()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_actor_name text;
  v_subject text;
  v_verb text;
  v_event_id bigint;
  v_member record;
begin
  -- Removing author metadata after account deletion is not a purchase edit.
  if tg_op = 'UPDATE' and pg_catalog.pg_trigger_depth() > 1 and v_actor is not null
    and not exists (select 1 from auth.users where id = v_actor) then
    return new;
  end if;
  if tg_op = 'UPDATE' and (to_jsonb(new) - 'updated_at') = (to_jsonb(old) - 'updated_at') then
    return new;
  end if;
  if v_actor is null then v_actor := new.created_by; end if;
  if v_actor is null then return new; end if;

  select nullif(btrim(full_name), '') into v_actor_name
  from public.profiles where id = v_actor;
  v_actor_name := coalesce(v_actor_name, 'Uma pessoa da casa');
  v_subject := case tg_table_name
    when 'entries' then 'um lançamento'
    when 'financial_cards' then 'um cartão'
    when 'goals' then 'uma meta'
    else 'uma movimentação de meta'
  end;
  v_verb := case when tg_op = 'INSERT' then 'adicionou' else 'alterou' end;

  for v_member in
    select hm.user_id from public.house_members hm
    where hm.house_id = new.house_id and hm.status = 'active' and hm.user_id <> v_actor
  loop
    insert into private.family_push_events(user_id, house_id, title, body)
      values (
        v_member.user_id,
        new.house_id,
        'Atividade da família',
        format('%s %s %s no Oria', v_actor_name, v_verb, v_subject)
      ) returning id into v_event_id;

    perform net.http_post(
      url := 'https://hrfsphtwslcjnpvcwdxl.supabase.co/functions/v1/family-push',
      body := jsonb_build_object(
        'event_id', v_event_id,
        'signature', private.family_push_signature(v_event_id)
      ),
      headers := jsonb_build_object('Content-Type', 'application/json'),
      timeout_milliseconds := 5000
    );
  end loop;

  return new;
end;
$$;

create function private.delete_own_account(p_confirmation text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  session_id_text text := auth.jwt()->>'session_id';
begin
  if actor is null or pg_catalog.btrim(p_confirmation) is distinct from 'EXCLUIR MINHA CONTA' then
    raise exception 'ORIA_ACCOUNT_CONFIRMATION';
  end if;
  if not exists (
    select 1 from auth.sessions s where s.id::text = session_id_text and s.user_id = actor
      and s.created_at >= now() - interval '10 minutes'
  ) then raise exception 'ORIA_ACCOUNT_RECENT_LOGIN'; end if;

  perform 1 from auth.users u where u.id = actor for update;
  if not found then raise exception 'ORIA_ACCOUNT_RECENT_LOGIN'; end if;
  if exists (select 1 from public.houses h where h.owner_id = actor) then
    raise exception 'ORIA_ACCOUNT_OWNS_FAMILY';
  end if;
  perform 1 from public.house_members m
    where m.status = 'active' and m.house_id in (
      select my.house_id from public.house_members my
      where my.user_id = actor and my.status = 'active' and my.role = 'admin'
    ) order by m.house_id, m.user_id for update;
  if exists (select 1 from public.house_members m
    where m.user_id = actor and m.status = 'active' and m.role = 'admin'
      and not exists (select 1 from public.house_members other
        where other.house_id = m.house_id and other.user_id <> actor
          and other.role = 'admin' and other.status = 'active')
  ) then raise exception 'ORIA_FAMILY_LAST_ADMIN'; end if;
  delete from auth.users where id = actor;
end;
$$;

create function public.transfer_family_and_leave(p_house_id uuid, p_successor uuid, p_confirmation text)
returns void language sql security invoker set search_path = ''
return private.transfer_family_and_leave(p_house_id, p_successor, p_confirmation);

create function public.delete_own_account(p_confirmation text)
returns void language sql security invoker set search_path = ''
return private.delete_own_account(p_confirmation);

revoke execute on function private.transfer_family_and_leave(uuid, uuid, text),
  public.transfer_family_and_leave(uuid, uuid, text),
  private.delete_own_account(text), public.delete_own_account(text)
  from public, anon, authenticated;
grant execute on function private.transfer_family_and_leave(uuid, uuid, text),
  public.transfer_family_and_leave(uuid, uuid, text),
  private.delete_own_account(text), public.delete_own_account(text) to authenticated;

notify pgrst, 'reload schema';
commit;

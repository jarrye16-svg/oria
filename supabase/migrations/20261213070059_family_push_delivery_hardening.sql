-- Deploy together with the server-only worker. Existing subscriptions stay intact.
revoke execute on function public.get_push_event_for_delivery(bigint, text) from public, anon, authenticated, service_role;
revoke execute on function public.get_web_push_private_key(bigint, text) from public, anon, authenticated, service_role;
revoke execute on function public.mark_push_event_delivered(bigint, text) from public, anon, authenticated, service_role;
revoke execute on function public.remove_dead_push_subscription(bigint, text, text) from public, anon, authenticated, service_role;

create table private.family_push_daily_quota (
  quota_day date not null,
  scope text not null check (scope in ('house', 'user', 'member', 'actor')),
  subject uuid not null,
  member uuid not null,
  events integer not null check (events between 1 and 80),
  primary key (quota_day, scope, subject, member)
);
alter table private.family_push_daily_quota enable row level security;
revoke all on private.family_push_daily_quota from public, anon, authenticated, service_role;

-- A cap reached at any level rolls back the reservations at every level.
create function private.reserve_family_push_slot(p_house_id uuid, p_user_id uuid, p_actor_id uuid default null)
returns boolean
language plpgsql security definer set search_path = ''
as $$
declare
  v_day date := (statement_timestamp() at time zone 'America/Sao_Paulo')::date;
  v_none uuid := '00000000-0000-0000-0000-000000000000';
  v_scope record;
begin
  for v_scope in
    select * from (values
      (1, 'house', p_house_id, v_none, 80),
      (2, 'user', p_user_id, v_none, 20),
      (3, 'member', p_house_id, p_user_id, 8),
      (4, 'actor', p_actor_id, v_none, 30)
    ) as caps(lock_order, kind, subject, member, cap)
    where subject is not null
    order by lock_order
  loop
    insert into private.family_push_daily_quota as q (quota_day, scope, subject, member, events)
      values (v_day, v_scope.kind, v_scope.subject, v_scope.member, 1)
      on conflict (quota_day, scope, subject, member)
      do update set events = q.events + 1 where q.events < v_scope.cap;
    if not found then raise sqlstate 'PFP01'; end if;
  end loop;
  return true;
exception when sqlstate 'PFP01' then
  return false;
end;
$$;
revoke all on function private.reserve_family_push_slot(uuid, uuid, uuid) from public, anon, authenticated, service_role;

create function private.can_deliver_family_push(p_event_id bigint, p_house_id uuid, p_user_id uuid)
returns boolean
language sql stable set search_path = ''
as $$
  select exists(select 1 from public.house_members m
    where m.house_id = p_house_id and m.user_id = p_user_id and m.status = 'active');
$$;
revoke all on function private.can_deliver_family_push(bigint, uuid, uuid) from public, anon, authenticated, service_role;

-- The trusted worker pulls recent events. A row can be claimed exactly once.
-- The old signed callback is never used and has no API grants.
create function public.get_push_event_for_delivery(p_limit integer)
returns table (
  event_id bigint, title text, body text, endpoint text, p256dh text,
  auth_secret text, vapid_public_key text
)
language sql security definer set search_path = ''
as $$
  with candidates as (
    select e.id
    from private.family_push_events e
    where e.created_at >= statement_timestamp() - interval '5 minutes'
      and e.delivered_at is null and e.dispatch_started_at is null
    order by e.id
    limit least(50, greatest(1, coalesce(p_limit, 20)))
    for update skip locked
  ), claimed as (
    update private.family_push_events e
      set dispatch_started_at = statement_timestamp(), attempts = e.attempts + 1
      from candidates c where c.id = e.id
      returning e.*
  )
  select e.id, e.title, e.body, s.endpoint, s.p256dh, s.auth_secret, config.public_key
  from claimed e
  left join lateral (
    select ps.endpoint, ps.p256dh, ps.auth_secret
    from public.push_subscriptions ps
    where ps.user_id = e.user_id and private.can_deliver_family_push(e.id, e.house_id, e.user_id)
    order by ps.last_seen_at desc, ps.id
    limit 5
  ) s on true
  left join private.web_push_config config on config.singleton;
$$;
revoke all on function public.get_push_event_for_delivery(integer) from public, anon, authenticated;
grant execute on function public.get_push_event_for_delivery(integer) to service_role;

create function public.get_web_push_private_key(p_event_id bigint)
returns text
language plpgsql security definer set search_path = ''
as $$
declare v_key text;
begin
  update private.family_push_events e
    set private_key_claimed_at = statement_timestamp()
    where e.id = p_event_id and e.delivered_at is null
      and e.created_at >= statement_timestamp() - interval '5 minutes'
      and e.dispatch_started_at >= statement_timestamp() - interval '3 minutes'
      and e.private_key_claimed_at is null
      and private.can_deliver_family_push(e.id, e.house_id, e.user_id);
  if not found then return null; end if;
  select s.decrypted_secret into v_key
    from private.web_push_config c
    join vault.decrypted_secrets s on s.id = c.private_secret_id
    where c.singleton;
  return v_key;
end;
$$;
revoke all on function public.get_web_push_private_key(bigint) from public, anon, authenticated;
grant execute on function public.get_web_push_private_key(bigint) to service_role;

create function public.mark_push_event_delivered(p_event_id bigint)
returns void
language sql security definer set search_path = ''
as $$
  update private.family_push_events e set delivered_at = statement_timestamp()
    where e.id = p_event_id and e.delivered_at is null and e.dispatch_started_at is not null;
$$;
revoke all on function public.mark_push_event_delivered(bigint) from public, anon, authenticated;
grant execute on function public.mark_push_event_delivered(bigint) to service_role;

create function public.remove_dead_push_subscription(p_event_id bigint, p_endpoint text)
returns void
language sql security definer set search_path = ''
as $$
  delete from public.push_subscriptions s using private.family_push_events e
    where e.id = p_event_id and e.delivered_at is null
      and e.dispatch_started_at >= statement_timestamp() - interval '3 minutes'
      and e.user_id = s.user_id and s.endpoint = p_endpoint;
$$;
revoke all on function public.remove_dead_push_subscription(bigint, text) from public, anon, authenticated;
grant execute on function public.remove_dead_push_subscription(bigint, text) to service_role;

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
      and exists (select 1 from public.push_subscriptions s where s.user_id = hm.user_id)
    order by hm.user_id
  loop
    if private.reserve_family_push_slot(new.house_id, v_member.user_id, v_actor) then
      insert into private.family_push_events(user_id, house_id, title, body)
        values (v_member.user_id, new.house_id, 'Atividade da família',
          format('%s %s %s no Oria', v_actor_name, v_verb, v_subject));
    end if;
  end loop;

  return new;
end;
$$;


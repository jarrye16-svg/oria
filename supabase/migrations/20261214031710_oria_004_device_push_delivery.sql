-- ORIA-004. Apply after 20261213070059 on the same database.
-- Legacy subscriptions remain stored but require a fresh per-installation opt-in.
alter table public.push_subscriptions add column installation_id uuid;
create unique index push_subscription_account_installation
  on public.push_subscriptions(user_id, installation_id) where installation_id is not null;
alter table private.family_push_events
  add column kind text,
  add column resource_id uuid;
alter table private.family_push_events enable row level security;
alter table private.web_push_config enable row level security;

create table private.family_push_deliveries (
  event_id bigint not null references private.family_push_events(id) on delete cascade,
  subscription_id uuid not null references public.push_subscriptions(id) on delete cascade,
  attempts smallint not null default 0 check (attempts between 0 and 3),
  outcome text not null default 'pending' check (outcome in ('pending','accepted','discarded')),
  next_attempt_at timestamptz not null default statement_timestamp(),
  lease_until timestamptz,
  claim_id uuid,
  primary key (event_id, subscription_id)
);
create index family_push_ready on private.family_push_deliveries(next_attempt_at, event_id)
  where outcome = 'pending';
create index family_push_delivery_device on private.family_push_deliveries(subscription_id);
alter table private.family_push_deliveries enable row level security;
revoke all on private.family_push_deliveries from public, anon, authenticated, service_role;

create table private.family_push_tests (
  user_id uuid primary key references auth.users(id) on delete cascade,
  window_day date not null,
  attempts smallint not null check (attempts between 1 and 5),
  last_requested_at timestamptz not null
);
alter table private.family_push_tests enable row level security;
revoke all on private.family_push_tests from public, anon, authenticated, service_role;

create function private.push_endpoint_allowed(endpoint text)
returns boolean language sql immutable set search_path = ''
as $$
  select length(endpoint) between 20 and 2048 and endpoint ~
    '^https://(fcm[.]googleapis[.]com|updates[.]push[.]services[.]mozilla[.]com|web[.]push[.]apple[.]com|[a-z0-9-]+[.]push[.]apple[.]com|[a-z0-9-]+[.]notify[.]windows[.]com)/[^[:space:]#]+$';
$$;
revoke all on function private.push_endpoint_allowed(text) from public, anon, authenticated;

-- Provisioning remains an administrator operation. The public GET only reads the public key.
revoke execute on function public.get_or_create_web_push_key(text,text) from public, anon, authenticated;
grant execute on function public.get_or_create_web_push_key(text,text) to service_role;
revoke execute on function public.save_push_subscription(text,text,text) from public, anon, authenticated;

create function public.register_push_device(
  p_installation_id uuid, p_endpoint text, p_p256dh text, p_auth_secret text)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null or p_installation_id is null
    or private.push_endpoint_allowed(p_endpoint) is distinct from true
    or coalesce(p_p256dh,'') !~ '^[A-Za-z0-9_-]{87}$'
    or coalesce(p_auth_secret,'') !~ '^[A-Za-z0-9_-]{22}$'
  then raise exception 'Registro de notificação inválido'; end if;

  -- Serialize enrollment per account and bound device fanout.
  perform pg_advisory_xact_lock(hashtextextended('oria:push:' || auth.uid()::text, 0));
  if not exists (
    select 1 from public.push_subscriptions
    where user_id = auth.uid() and installation_id = p_installation_id
  ) and (select count(*) from public.push_subscriptions
    where user_id = auth.uid() and installation_id is not null) >= 10
  then raise exception 'Limite de aparelhos alcançado'; end if;

  -- Rotating the subscription removes its pending deliveries, but never touches other devices.
  delete from public.push_subscriptions where user_id = auth.uid()
    and installation_id = p_installation_id and endpoint <> p_endpoint;
  insert into public.push_subscriptions(user_id, installation_id, endpoint, p256dh, auth_secret)
  values (auth.uid(), p_installation_id, p_endpoint, p_p256dh, p_auth_secret)
  on conflict (endpoint) do update
    set installation_id = excluded.installation_id, p256dh = excluded.p256dh,
        auth_secret = excluded.auth_secret, last_seen_at = now()
    where public.push_subscriptions.user_id = auth.uid()
      and (public.push_subscriptions.installation_id is null
        or public.push_subscriptions.installation_id = p_installation_id);
  if not found then raise exception 'Inscrição vinculada a outro aparelho'; end if;
end;
$$;
revoke all on function public.register_push_device(uuid,text,text,text) from public, anon;
grant execute on function public.register_push_device(uuid,text,text,text) to authenticated;

create function public.get_push_device_state(p_installation_id uuid, p_endpoint text)
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1 from public.push_subscriptions where user_id = auth.uid()
      and installation_id = p_installation_id and (p_endpoint is null or endpoint = p_endpoint)
  );
$$;
revoke all on function public.get_push_device_state(uuid,text) from public, anon;
grant execute on function public.get_push_device_state(uuid,text) to authenticated;

create function public.remove_push_device(p_installation_id uuid)
returns void language sql security definer set search_path = ''
as $$
  delete from public.push_subscriptions
    where auth.uid() is not null and user_id = auth.uid() and installation_id = p_installation_id;
$$;
revoke all on function public.remove_push_device(uuid) from public, anon;
grant execute on function public.remove_push_device(uuid) to authenticated;

create function private.push_shared_resource(row_data jsonb)
returns boolean language sql immutable set search_path = ''
as $$
  select coalesce(row_data is not null
     and coalesce(row_data->>'is_private', 'false') = 'false'
     and coalesce(row_data->>'visibility', 'shared') in ('shared','house','household'), false);
$$;
revoke all on function private.push_shared_resource(jsonb) from public, anon, authenticated;

create function private.queue_family_push(
  p_house uuid, p_actor uuid, p_kind text, p_resource uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare recipient record; event bigint;
begin
  if p_actor is null or not exists (
    select 1 from public.house_members where house_id = p_house and user_id = p_actor and status = 'active'
  ) then return; end if;

  for recipient in
    select hm.user_id from public.house_members hm
    where hm.house_id = p_house and hm.user_id <> p_actor and hm.status = 'active'
      and exists (select 1 from public.push_subscriptions ps where ps.user_id = hm.user_id
        and ps.installation_id is not null)
    order by hm.user_id
  loop
    if private.reserve_family_push_slot(p_house, recipient.user_id, p_actor) then
      -- Use event codes only. No names, amounts, or arbitrary message content enter the queue.
      insert into private.family_push_events(user_id,house_id,title,body,kind,resource_id)
      values (recipient.user_id,p_house,'','',p_kind,p_resource) returning id into event;
      insert into private.family_push_deliveries(event_id, subscription_id)
      select event, s.id from public.push_subscriptions s
        where s.user_id = recipient.user_id and s.installation_id is not null;
    end if;
  end loop;
end;
$$;
revoke all on function private.queue_family_push(uuid,uuid,text,uuid)
  from public, anon, authenticated, service_role;

create or replace function private.notify_other_house_members()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  data jsonb;
  previous jsonb;
  house uuid;
  actor uuid := auth.uid();
  resource uuid;
  kind text;
  current_goal record;
begin
  -- Skip derived entries and balance writes from other triggers.
  if pg_trigger_depth() > 1 then
    if tg_op = 'DELETE' then return old; else return new; end if;
  end if;
  if tg_op <> 'INSERT' then previous := to_jsonb(old); end if;
  if tg_op = 'DELETE' then data := previous; else data := to_jsonb(new); end if;
  if not private.push_shared_resource(data) or
    (tg_op = 'UPDATE' and (not private.push_shared_resource(previous)
      or (data - 'updated_at') = (previous - 'updated_at')))
  then
    if tg_op = 'DELETE' then return old; else return new; end if;
  end if;
  house := (data->>'house_id')::uuid;
  resource := (data->>'id')::uuid;
  if tg_table_name = 'entries' then
    kind := case tg_op when 'DELETE' then 'entry_deleted' when 'UPDATE' then 'entry_updated'
      else case when data->>'type' = 'income' then 'income_created' else 'expense_created' end end;
  elsif tg_table_name = 'financial_cards' and tg_op = 'INSERT' then
    kind := 'card_created';
  elsif tg_table_name = 'goals' then
    if tg_op = 'UPDATE' and (data->>'target_amount')::numeric > 0
      and (data->>'current_amount')::numeric >= (data->>'target_amount')::numeric
      and (previous->>'current_amount')::numeric < (previous->>'target_amount')::numeric
    then kind := 'goal_completed';
    elsif tg_op = 'INSERT' then kind := 'goal_created'; end if;
  elsif tg_table_name = 'goal_movements' and tg_op = 'INSERT' then
    resource := (data->>'goal_id')::uuid;
    select g.current_amount, g.target_amount into current_goal from public.goals g
    where g.id = resource and g.house_id = house and private.push_shared_resource(to_jsonb(g));
    if found then
      kind := case when data->>'kind' = 'withdraw' then 'goal_withdrawal'
        when current_goal.target_amount > 0 and current_goal.current_amount >= current_goal.target_amount
          and current_goal.current_amount - (data->>'amount')::numeric < current_goal.target_amount
        then 'goal_completed' else 'goal_deposit' end;
    end if;
  end if;
  if kind is not null then perform private.queue_family_push(house,actor,kind,resource); end if;
  if tg_op = 'DELETE' then return old; else return new; end if;
exception when others then
  -- The outbox rolls back with an aborted operation. An outbox fault alone cannot reject a valid write.
  raise warning 'ORIA_PUSH_OUTBOX_ERROR [%]', SQLSTATE;
  if tg_op = 'DELETE' then return old; else return new; end if;
end;
$$;
revoke all on function private.notify_other_house_members() from public, anon, authenticated, service_role;
create trigger notify_family_entry_deletion after delete on public.entries
  for each row execute function private.notify_other_house_members();

create function public.request_push_device_test(p_house_id uuid,p_installation_id uuid,p_endpoint text)
returns text language plpgsql security definer set search_path = ''
as $$
declare
  device uuid; event bigint;
  instant timestamptz := statement_timestamp();
  day_utc date := (statement_timestamp() at time zone 'UTC')::date;
begin
  if auth.uid() is null or not public.is_house_member(p_house_id) then return 'unavailable'; end if;
  select id into device from public.push_subscriptions
  where user_id = auth.uid() and installation_id = p_installation_id and endpoint = p_endpoint;
  if not found then return 'unavailable'; end if;
  insert into private.family_push_tests as r(user_id,window_day,attempts,last_requested_at)
  values (auth.uid(),day_utc,1,instant)
  on conflict (user_id) do update set
    window_day = excluded.window_day,
    attempts = case when r.window_day = excluded.window_day then r.attempts + 1 else 1 end,
    last_requested_at = excluded.last_requested_at
  where r.last_requested_at <= instant - interval '1 minute'
    and (r.window_day <> excluded.window_day or r.attempts < 5);
  if not found then return 'limited'; end if;
  insert into private.family_push_events(user_id,house_id,title,body,kind)
  values (auth.uid(),p_house_id,'','','device_test') returning id into event;
  insert into private.family_push_deliveries(event_id,subscription_id) values(event,device);
  return 'queued';
end;
$$;
revoke all on function public.request_push_device_test(uuid,uuid,text) from public, anon;
grant execute on function public.request_push_device_test(uuid,uuid,text) to authenticated;

-- The original worker must stop at rollout. Only the new service-role RPCs can lease or send.
revoke execute on function public.get_push_event_for_delivery(integer) from service_role;
revoke execute on function public.get_web_push_private_key(bigint) from service_role;
revoke execute on function public.mark_push_event_delivered(bigint) from service_role;
revoke execute on function public.remove_dead_push_subscription(bigint,text) from service_role;

create function public.claim_push_deliveries(p_limit integer default 16)
returns table(event_id text, subscription_id uuid, claim_id uuid)
language sql security definer set search_path = ''
as $$
  with candidates as (
    select d.event_id,d.subscription_id
      from private.family_push_deliveries d
      join private.family_push_events e on e.id = d.event_id
     where d.outcome = 'pending' and d.attempts < 3
       and d.next_attempt_at <= statement_timestamp()
       and (d.lease_until is null or d.lease_until <= statement_timestamp())
       and e.created_at >= statement_timestamp() - interval '10 minutes'
     order by d.next_attempt_at,d.event_id,d.subscription_id
     limit least(24,greatest(1,coalesce(p_limit,16)))
     for update of d skip locked
  )
  update private.family_push_deliveries d
  set attempts=d.attempts+1,claim_id=gen_random_uuid(),
      lease_until=statement_timestamp()+interval '45 seconds'
   from candidates c where c.event_id=d.event_id and c.subscription_id=d.subscription_id
   returning d.event_id::text,d.subscription_id,d.claim_id;
$$;
revoke all on function public.claim_push_deliveries(integer) from public, anon, authenticated;
grant execute on function public.claim_push_deliveries(integer) to service_role;

create function public.authorize_push_delivery(p_event_id bigint,p_subscription_id uuid,p_claim_id uuid)
returns table (
  kind text, installation_id uuid, endpoint text, p256dh text, auth_secret text,
  vapid_public_key text, vapid_private_key text
)
language sql security definer set search_path = ''
as $$
  select e.kind,s.installation_id,s.endpoint,s.p256dh,s.auth_secret,c.public_key,v.decrypted_secret
    from private.family_push_deliveries d
    join private.family_push_events e on e.id=d.event_id
    join public.push_subscriptions s on s.id=d.subscription_id and s.user_id=e.user_id
    left join private.web_push_config c on c.singleton
    left join vault.decrypted_secrets v on v.id=c.private_secret_id
   where d.event_id=p_event_id and d.subscription_id=p_subscription_id and d.claim_id=p_claim_id
     and d.outcome='pending' and d.lease_until>statement_timestamp()
     and s.installation_id is not null and private.push_endpoint_allowed(s.endpoint)
     and exists(select 1 from public.house_members hm where hm.house_id=e.house_id
       and hm.user_id=e.user_id and hm.status='active')
     and case
       when e.kind in ('device_test','entry_deleted') then true
       when e.kind in ('entry_updated','income_created','expense_created') then exists(
         select 1 from public.entries r where r.id=e.resource_id and r.house_id=e.house_id
           and private.push_shared_resource(to_jsonb(r)))
       when e.kind='card_created' then exists(
         select 1 from public.financial_cards r where r.id=e.resource_id and r.house_id=e.house_id
           and private.push_shared_resource(to_jsonb(r)))
       when e.kind in ('goal_created','goal_completed','goal_deposit','goal_withdrawal') then exists(
         select 1 from public.goals r where r.id=e.resource_id and r.house_id=e.house_id
           and private.push_shared_resource(to_jsonb(r)))
       else false
     end;
$$;
revoke all on function public.authorize_push_delivery(bigint,uuid,uuid) from public, anon, authenticated;
grant execute on function public.authorize_push_delivery(bigint,uuid,uuid) to service_role;

create function public.finish_push_delivery(
  p_event_id bigint,p_subscription_id uuid,p_claim_id uuid,p_result text)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if p_result not in ('accepted','retry','discarded','expired') or p_result is null then
    raise exception 'Resultado de push inválido';
  end if;
  update private.family_push_deliveries d set
    outcome=case when p_result='accepted' then 'accepted'
      when p_result='retry' and d.attempts<3 then 'pending' else 'discarded' end,
    claim_id=null, lease_until=null,
    next_attempt_at=statement_timestamp() + make_interval(secs=>30*(d.attempts*d.attempts))
  where d.event_id=p_event_id and d.subscription_id=p_subscription_id
    and d.claim_id=p_claim_id and d.lease_until>statement_timestamp()
    and d.outcome='pending';
  if found and p_result='expired' then
    delete from public.push_subscriptions where id=p_subscription_id;
  end if;
end;
$$;
revoke all on function public.finish_push_delivery(bigint,uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.finish_push_delivery(bigint,uuid,uuid,text) to service_role;

create function public.prune_push_delivery_log()
returns void language plpgsql security definer set search_path = ''
as $$
begin
  with stale as (
    select d.event_id,d.subscription_id
      from private.family_push_deliveries d
      join private.family_push_events e on e.id=d.event_id
     where d.outcome='pending'
       and (d.lease_until is null or d.lease_until <= statement_timestamp())
       and (d.attempts=3 or e.created_at < statement_timestamp() - interval '10 minutes')
     order by d.event_id limit 100
     for update of d skip locked
  )
  update private.family_push_deliveries d
    set outcome='discarded',claim_id=null,lease_until=null
    from stale s where d.event_id=s.event_id and d.subscription_id=s.subscription_id;
  delete from private.family_push_events where id in (
    select id from private.family_push_events
    where kind is not null and created_at < statement_timestamp() - interval '7 days'
    order by id limit 100
  );
end;
$$;
revoke all on function public.prune_push_delivery_log() from public, anon, authenticated;
grant execute on function public.prune_push_delivery_log() to service_role;

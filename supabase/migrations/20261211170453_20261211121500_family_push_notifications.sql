-- Opt-in Web Push for household activity. Notification text deliberately
-- omits amounts and notes. The event is sent only to other active members.

create extension if not exists pg_net;

do $$
begin
  if not exists (
    select 1 from vault.secrets where name = 'oria_family_push_hmac_key'
  ) then
    perform vault.create_secret(
      encode(extensions.gen_random_bytes(32), 'hex'),
      'oria_family_push_hmac_key',
      'Signing key for internal Oria family push events',
      null
    );
  end if;
end;
$$;

create or replace function private.family_push_signature(p_event_id bigint)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_secret text;
begin
  select decrypted_secret into v_secret
  from vault.decrypted_secrets
  where name = 'oria_family_push_hmac_key'
  limit 1;
  if v_secret is null then raise exception 'Push signing key is unavailable'; end if;
  return encode(
    extensions.hmac(
      convert_to('oria:family-push:' || p_event_id::text, 'UTF8'),
      convert_to(v_secret, 'UTF8'),
      'sha256'
    ),
    'hex'
  );
end;
$$;
revoke all on function private.family_push_signature(bigint) from public, anon, authenticated;

create table if not exists public.push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  endpoint text not null unique,
  p256dh text not null,
  auth_secret text not null,
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  constraint push_endpoint_https check (endpoint like 'https://%'),
  constraint push_key_lengths check (length(p256dh) between 40 and 256 and length(auth_secret) between 16 and 256)
);
alter table public.push_subscriptions enable row level security;
revoke all on public.push_subscriptions from public, anon, authenticated;

create table if not exists private.family_push_events (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  house_id uuid not null references public.houses(id) on delete cascade,
  title text not null,
  body text not null,
  created_at timestamptz not null default now(),
  delivered_at timestamptz,
  dispatch_started_at timestamptz,
  private_key_claimed_at timestamptz,
  attempts integer not null default 0 check (attempts >= 0)
);
create index if not exists family_push_events_pending_idx
  on private.family_push_events (created_at) where delivered_at is null;
revoke all on private.family_push_events from public, anon, authenticated;

create table if not exists private.web_push_config (
  singleton boolean primary key default true check (singleton),
  public_key text not null,
  private_secret_id uuid not null,
  created_at timestamptz not null default now()
);
revoke all on private.web_push_config from public, anon, authenticated;

create or replace function public.save_push_subscription(
  p_endpoint text, p_p256dh text, p_auth_secret text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Usuário não autenticado'; end if;
  if p_endpoint is null or length(p_endpoint) > 2048 or p_endpoint not like 'https://%'
     or length(coalesce(p_p256dh, '')) not between 40 and 256
     or length(coalesce(p_auth_secret, '')) not between 16 and 256 then
    raise exception 'Inscrição de notificação inválida';
  end if;

  insert into public.push_subscriptions(user_id, endpoint, p256dh, auth_secret)
  values (auth.uid(), p_endpoint, p_p256dh, p_auth_secret)
  on conflict (endpoint) do update
    set user_id = excluded.user_id,
        p256dh = excluded.p256dh,
        auth_secret = excluded.auth_secret,
        last_seen_at = now()
    where public.push_subscriptions.user_id = auth.uid();

  if not found then raise exception 'Esta inscrição pertence a outro aparelho'; end if;
end;
$$;
revoke all on function public.save_push_subscription(text, text, text) from public, anon;
grant execute on function public.save_push_subscription(text, text, text) to authenticated;

create or replace function public.remove_push_subscription(p_endpoint text)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.push_subscriptions
  where user_id = auth.uid() and endpoint = p_endpoint;
$$;
revoke all on function public.remove_push_subscription(text) from public, anon;
grant execute on function public.remove_push_subscription(text) to authenticated;

-- Authenticated setup may create one VAPID keypair. The private key is stored
-- in Supabase Vault and is only readable with a valid, one-time event signature.
create or replace function public.get_or_create_web_push_key(
  p_proposed_public_key text, p_proposed_private_key text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_public text;
  v_secret_id uuid;
begin
  if auth.uid() is null then raise exception 'Usuário não autenticado'; end if;
  perform pg_advisory_xact_lock(hashtext('oria-web-push-vapid-key'));
  select public_key into v_public from private.web_push_config where singleton = true;
  if v_public is not null then return v_public; end if;
  if length(coalesce(p_proposed_public_key, '')) < 40 or length(coalesce(p_proposed_private_key, '')) < 30 then
    raise exception 'Par de chaves Web Push inválido';
  end if;
  v_secret_id := vault.create_secret(
    p_proposed_private_key,
    'oria_web_push_vapid_private_key',
    'Private VAPID signing key for Oria household notifications',
    null
  );
  insert into private.web_push_config(singleton, public_key, private_secret_id)
    values (true, p_proposed_public_key, v_secret_id);
  return p_proposed_public_key;
end;
$$;
revoke all on function public.get_or_create_web_push_key(text, text) from public, anon;
grant execute on function public.get_or_create_web_push_key(text, text) to authenticated;

create or replace function public.get_web_push_private_key(
  p_event_id bigint, p_signature text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_private_key text;
begin
  if p_signature is distinct from private.family_push_signature(p_event_id) then
    raise exception 'Assinatura de evento inválida';
  end if;
  if not exists (
    select 1 from private.family_push_events e
    where e.id = p_event_id and e.delivered_at is null
      and e.dispatch_started_at > now() - interval '3 minutes'
      and e.private_key_claimed_at is null
  ) then raise exception 'Evento de envio indisponível'; end if;
  update private.family_push_events
    set private_key_claimed_at = now()
    where id = p_event_id and private_key_claimed_at is null;
  if not found then raise exception 'Chave deste envio já foi consultada'; end if;
  select s.decrypted_secret into v_private_key
  from private.web_push_config c
  join vault.decrypted_secrets s on s.id = c.private_secret_id
  where c.singleton = true
  limit 1;
  return v_private_key;
end;
$$;
revoke all on function public.get_web_push_private_key(bigint, text) from public;
grant execute on function public.get_web_push_private_key(bigint, text) to anon, authenticated;

create or replace function public.get_web_push_public_key()
returns text
language sql
security definer
set search_path = ''
as $$
  select public_key from private.web_push_config
  where singleton = true and auth.uid() is not null
  limit 1;
$$;
revoke all on function public.get_web_push_public_key() from public, anon, authenticated;
grant execute on function public.get_web_push_public_key() to authenticated;

create or replace function public.get_push_event_for_delivery(
  p_event_id bigint, p_signature text
)
returns table (
  user_id uuid, title text, body text, endpoint text, p256dh text, auth_secret text,
  vapid_public_key text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event private.family_push_events%rowtype;
begin
  if p_signature is distinct from private.family_push_signature(p_event_id) then
    raise exception 'Assinatura de evento inválida';
  end if;

  update private.family_push_events e
    set attempts = attempts + 1,
        dispatch_started_at = now()
    where e.id = p_event_id and e.delivered_at is null
      and e.dispatch_started_at is null
    returning e.* into v_event;
  if not found then return; end if;

  return query
    select v_event.user_id, v_event.title, v_event.body,
      ps.endpoint, ps.p256dh, ps.auth_secret, c.public_key
    from public.push_subscriptions ps
    cross join private.web_push_config c
    where ps.user_id = v_event.user_id;
end;
$$;
revoke all on function public.get_push_event_for_delivery(bigint, text) from public;
grant execute on function public.get_push_event_for_delivery(bigint, text) to anon, authenticated;

create or replace function public.mark_push_event_delivered(p_event_id bigint, p_signature text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_signature is distinct from private.family_push_signature(p_event_id) then
    raise exception 'Assinatura de evento inválida';
  end if;
  update private.family_push_events set delivered_at = now()
  where id = p_event_id and delivered_at is null;
end;
$$;
revoke all on function public.mark_push_event_delivered(bigint, text) from public;
grant execute on function public.mark_push_event_delivered(bigint, text) to anon, authenticated;

create or replace function public.remove_dead_push_subscription(
  p_event_id bigint, p_signature text, p_endpoint text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_signature is distinct from private.family_push_signature(p_event_id) then
    raise exception 'Assinatura de evento inválida';
  end if;
  delete from public.push_subscriptions ps
  using private.family_push_events e
  where e.id = p_event_id and ps.user_id = e.user_id and ps.endpoint = p_endpoint;
end;
$$;
revoke all on function public.remove_dead_push_subscription(bigint, text, text) from public;
grant execute on function public.remove_dead_push_subscription(bigint, text, text) to anon, authenticated;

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

drop trigger if exists notify_family_entry_changes on public.entries;
create trigger notify_family_entry_changes after insert or update on public.entries
  for each row execute function private.notify_other_house_members();
drop trigger if exists notify_family_card_changes on public.financial_cards;
create trigger notify_family_card_changes after insert or update on public.financial_cards
  for each row execute function private.notify_other_house_members();
drop trigger if exists notify_family_goal_changes on public.goals;
create trigger notify_family_goal_changes after insert or update on public.goals
  for each row execute function private.notify_other_house_members();
drop trigger if exists notify_family_goal_movement_changes on public.goal_movements;
create trigger notify_family_goal_movement_changes after insert or update on public.goal_movements
  for each row execute function private.notify_other_house_members();

-- The database schedules the worker without placing any service_role credentials in pg_net.
create extension if not exists pg_cron;

-- Only owned server jobs may read scheduled request and response contents.
revoke select on net.http_request_queue, net._http_response from public, anon, authenticated;

create table private.oria_push_tick_nonces (
  nonce uuid primary key,
  consumed_at timestamptz not null default statement_timestamp()
);
alter table private.oria_push_tick_nonces enable row level security;
revoke all on private.oria_push_tick_nonces from public, anon, authenticated, service_role;

create function private.oria_push_tick_mac(p_timestamp bigint, p_nonce uuid)
returns bytea language sql security definer set search_path = ''
as $$
  select extensions.hmac(
    convert_to('oria:push-tick:v1:' || p_timestamp::text || ':' || p_nonce::text, 'UTF8'),
    convert_to(v.decrypted_secret, 'UTF8'), 'sha256')
  from vault.decrypted_secrets v where v.name = 'oria_family_push_hmac_key' limit 1;
$$;
revoke all on function private.oria_push_tick_mac(bigint,uuid) from public, anon, authenticated, service_role;

create function public.consume_oria_push_tick(p_timestamp bigint, p_nonce uuid, p_signature text)
returns boolean language plpgsql security definer set search_path = ''
as $$
declare
  expected bytea;
  presented bytea;
  mismatch integer := 0;
  seconds bigint := floor(extract(epoch from statement_timestamp()))::bigint;
  byte_index integer;
begin
  if p_timestamp is null or p_timestamp < seconds - 45 or p_timestamp > seconds + 5
    or p_nonce is null or coalesce(p_signature, '') !~ '^[0-9a-f]{64}$' then return false; end if;
  expected := private.oria_push_tick_mac(p_timestamp, p_nonce);
  if expected is null then return false; end if;
  presented := decode(p_signature, 'hex');
  for byte_index in 0..31 loop
    mismatch := mismatch | (get_byte(presented, byte_index) # get_byte(expected, byte_index));
  end loop;
  if mismatch <> 0 then return false; end if;
  insert into private.oria_push_tick_nonces(nonce) values (p_nonce) on conflict do nothing;
  return found;
end;
$$;
revoke all on function public.consume_oria_push_tick(bigint,uuid,text) from public, anon, authenticated;
grant execute on function public.consume_oria_push_tick(bigint,uuid,text) to service_role;

create function private.enqueue_oria_push_tick()
returns bigint language plpgsql security definer set search_path = ''
as $$
declare
  instant bigint := floor(extract(epoch from statement_timestamp()))::bigint;
  nonce uuid := gen_random_uuid();
  signature text;
begin
  delete from private.oria_push_tick_nonces where consumed_at < statement_timestamp() - interval '10 minutes';
  signature := encode(private.oria_push_tick_mac(instant,nonce), 'hex');
  if signature is null then raise exception 'ORA push scheduler signing key unavailable'; end if;
  return net.http_post(
    url := 'https://hrfsphtwslcjnpvcwdxl.supabase.co/functions/v1/family-push-tick',
    headers := jsonb_build_object('Content-Type','application/json'),
    body := jsonb_build_object('timestamp',instant,'nonce',nonce,'signature',signature),
    timeout_milliseconds := 30000);
end;
$$;
revoke all on function private.enqueue_oria_push_tick() from public, anon, authenticated, service_role;

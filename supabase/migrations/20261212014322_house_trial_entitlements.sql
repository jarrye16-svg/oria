-- Trial access is owned by the household. Email fingerprints are keyed in
-- Supabase Vault so deleting/recreating an Auth account cannot restart a trial.

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

do $$
begin
  if not exists (
    select 1 from vault.secrets where name = 'oria_trial_email_hmac_key'
  ) then
    perform vault.create_secret(
      encode(extensions.gen_random_bytes(32), 'hex'),
      'oria_trial_email_hmac_key',
      'HMAC key for privacy-preserving one-trial-per-email enforcement',
      null
    );
  end if;
end;
$$;

create table if not exists private.trial_email_claims (
  email_fingerprint text primary key,
  user_id uuid references auth.users(id) on delete set null,
  trial_start date not null,
  trial_end date not null,
  trial_used boolean not null default false,
  first_house_id uuid,
  created_at timestamptz not null default now(),
  constraint trial_email_claims_fingerprint_format
    check (email_fingerprint ~ '^[0-9a-f]{64}$'),
  constraint trial_email_claims_date_order check (trial_end >= trial_start)
);
revoke all on private.trial_email_claims from public, anon, authenticated;

create or replace function private.email_fingerprint(p_email text)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_secret text;
begin
  if p_email is null or btrim(p_email) = '' then
    return null;
  end if;

  select decrypted_secret into v_secret
  from vault.decrypted_secrets
  where name = 'oria_trial_email_hmac_key'
  limit 1;

  if v_secret is null then
    raise exception 'Trial security key is unavailable';
  end if;

  return encode(
    extensions.hmac(
      convert_to(lower(btrim(p_email)), 'UTF8'),
      convert_to(v_secret, 'UTF8'),
      'sha256'
    ),
    'hex'
  );
end;
$$;
revoke all on function private.email_fingerprint(text) from public, anon, authenticated;

alter table public.houses
  add column access_status text not null default 'teste_expirado',
  add column trial_start date,
  add column trial_end date,
  add column access_until timestamptz,
  add column subscription_origin text;

alter table public.houses
  add constraint houses_access_status_check
    check (access_status in (
      'em_teste', 'ativa', 'teste_expirado', 'assinatura_vencida', 'cancelada'
    )),
  add constraint houses_subscription_origin_check
    check (subscription_origin is null or subscription_origin in ('asaas', 'google_play')),
  add constraint houses_trial_dates_check
    check (trial_start is null or trial_end is null or trial_end >= trial_start);

create or replace function private.access_status_at(
  p_status text,
  p_trial_end date,
  p_access_until timestamptz,
  p_server_now timestamptz
)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when p_status = 'em_teste'
      and (p_trial_end is null or p_trial_end < (p_server_now at time zone 'America/Sao_Paulo')::date)
      then 'teste_expirado'
    when p_status in ('ativa', 'cancelada')
      and p_access_until is not null and p_access_until <= p_server_now
      then 'assinatura_vencida'
    else p_status
  end;
$$;
revoke all on function private.access_status_at(text, date, timestamptz, timestamptz)
  from public, anon, authenticated;

-- Existing customers receive a single 30-calendar-day grace window beginning
-- on rollout day in Brasília. No financial rows are touched.
with rollout as (
  select (now() at time zone 'America/Sao_Paulo')::date as start_date
)
update public.houses h
set access_status = 'em_teste',
    trial_start = rollout.start_date,
    trial_end = rollout.start_date + 29,
    access_until = ((rollout.start_date + 30)::timestamp at time zone 'America/Sao_Paulo'),
    subscription_origin = null
from rollout;

-- Existing emails are represented only by keyed HMAC fingerprints, never stored
-- in this table. The rows survive Auth account deletion by design.
insert into private.trial_email_claims (
  email_fingerprint, user_id, trial_start, trial_end, trial_used, first_house_id
)
select
  private.email_fingerprint(u.email),
  u.id,
  (now() at time zone 'America/Sao_Paulo')::date,
  (now() at time zone 'America/Sao_Paulo')::date + 29,
  exists (select 1 from public.house_members hm where hm.user_id = u.id and hm.status = 'active'),
  (select hm.house_id from public.house_members hm where hm.user_id = u.id and hm.status = 'active' order by hm.created_at, hm.house_id limit 1)
from auth.users u
where u.email is not null
on conflict (email_fingerprint) do nothing;

create or replace function private.claim_trial_email_for_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_fingerprint text;
  v_start date;
  v_end date;
  v_used boolean;
  v_house uuid;
begin
  v_fingerprint := private.email_fingerprint(new.email);
  if v_fingerprint is null then
    return new;
  end if;

  if tg_op = 'INSERT' then
    v_start := (new.created_at at time zone 'America/Sao_Paulo')::date;
    v_end := v_start + 29;
    insert into private.trial_email_claims(email_fingerprint, user_id, trial_start, trial_end)
    values (v_fingerprint, new.id, v_start, v_end)
    on conflict (email_fingerprint) do nothing;
    update private.trial_email_claims
      set user_id = new.id
      where email_fingerprint = v_fingerprint and user_id is null;
    return new;
  end if;

  if old.email is distinct from new.email then
    select trial_start, trial_end, trial_used, first_house_id
      into v_start, v_end, v_used, v_house
      from private.trial_email_claims
      where user_id = new.id
      order by created_at, email_fingerprint
      limit 1;
    if v_start is not null then
      insert into private.trial_email_claims(
        email_fingerprint, user_id, trial_start, trial_end, trial_used, first_house_id
      ) values (v_fingerprint, new.id, v_start, v_end, v_used, v_house)
      on conflict (email_fingerprint) do nothing;
      update private.trial_email_claims
        set user_id = new.id
        where email_fingerprint = v_fingerprint and user_id is null;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists on_auth_user_claim_trial on auth.users;
create trigger on_auth_user_claim_trial
after insert or update of email on auth.users
for each row execute function private.claim_trial_email_for_auth_user();

create or replace function private.consume_trial_on_house_membership()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_email text;
  v_start date;
  v_end date;
begin
  if new.status <> 'active' then return new; end if;

  select email into v_email from auth.users where id = new.user_id;
  if v_email is null then return new; end if;

  select trial_start, trial_end into v_start, v_end
  from public.houses where id = new.house_id;

  insert into private.trial_email_claims(
    email_fingerprint, user_id, trial_start, trial_end, trial_used, first_house_id
  ) values (
    private.email_fingerprint(v_email), new.user_id,
    coalesce(v_start, (now() at time zone 'America/Sao_Paulo')::date),
    coalesce(v_end, (now() at time zone 'America/Sao_Paulo')::date - 1),
    true, new.house_id
  )
  on conflict (email_fingerprint) do update
    set user_id = coalesce(private.trial_email_claims.user_id, excluded.user_id),
        trial_start = excluded.trial_start,
        trial_end = excluded.trial_end,
        trial_used = true,
        first_house_id = coalesce(private.trial_email_claims.first_house_id, excluded.first_house_id);

  return new;
end;
$$;

drop trigger if exists on_house_member_consume_trial on public.house_members;
create trigger on_house_member_consume_trial
after insert or update of status on public.house_members
for each row execute function private.consume_trial_on_house_membership();

create or replace function public.house_write_allowed(p_house_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_house_member(p_house_id) and exists (
    select 1 from public.houses h
    where h.id = p_house_id
      and (
        (private.access_status_at(h.access_status, h.trial_end, h.access_until, now()) = 'em_teste'
          and h.trial_end is not null
          and h.trial_end >= (now() at time zone 'America/Sao_Paulo')::date)
        or (private.access_status_at(h.access_status, h.trial_end, h.access_until, now()) in ('ativa', 'cancelada')
          and h.access_until > now())
      )
  );
$$;
revoke all on function public.house_write_allowed(uuid) from public, anon;
grant execute on function public.house_write_allowed(uuid) to authenticated;

create or replace function public.get_house_access(p_house_id uuid)
returns table (
  house_id uuid,
  access_status text,
  trial_start date,
  trial_end date,
  access_until timestamptz,
  subscription_origin text,
  server_now timestamptz,
  trial_days_remaining integer,
  can_read boolean,
  can_write boolean
)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not public.is_house_member(p_house_id) then
    raise exception 'Casa não encontrada ou sem acesso';
  end if;

  return query
  select h.id,
    private.access_status_at(h.access_status, h.trial_end, h.access_until, now()),
    h.trial_start, h.trial_end, h.access_until,
    h.subscription_origin, now(),
    case when private.access_status_at(h.access_status, h.trial_end, h.access_until, now()) = 'em_teste' and h.trial_end is not null
      then greatest(0, h.trial_end - (now() at time zone 'America/Sao_Paulo')::date + 1)
      else null end,
    true,
    public.house_write_allowed(h.id)
  from public.houses h where h.id = p_house_id;
end;
$$;
revoke all on function public.get_house_access(uuid) from public, anon;
grant execute on function public.get_house_access(uuid) to authenticated;

-- Entitlement fields cannot be forged through a direct INSERT. Household
-- creation is only allowed through the SECURITY DEFINER RPC below.
drop policy if exists houses_insert_owner on public.houses;
create policy houses_insert_owner on public.houses for insert to authenticated
  with check (false);

create or replace function private.require_house_write_access()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_house_id uuid;
begin
  if tg_op = 'DELETE' then v_house_id := old.house_id;
  else v_house_id := new.house_id;
  end if;
  if not public.house_write_allowed(v_house_id) then
    raise exception 'ORIA_PLAN_REQUIRED'
      using errcode = 'P0001', detail = 'This household is in read-only mode.';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

drop trigger if exists require_access_entries on public.entries;
create trigger require_access_entries before insert or update or delete on public.entries
  for each row execute function private.require_house_write_access();
drop trigger if exists require_access_entry_groups on public.entry_groups;
create trigger require_access_entry_groups before insert or update or delete on public.entry_groups
  for each row execute function private.require_house_write_access();
drop trigger if exists require_access_financial_cards on public.financial_cards;
create trigger require_access_financial_cards before insert or update or delete on public.financial_cards
  for each row execute function private.require_house_write_access();
drop trigger if exists require_access_goals on public.goals;
create trigger require_access_goals before insert or update or delete on public.goals
  for each row execute function private.require_house_write_access();
drop trigger if exists require_access_goal_movements on public.goal_movements;
create trigger require_access_goal_movements before insert or update or delete on public.goal_movements
  for each row execute function private.require_house_write_access();

create or replace function private.prevent_client_entitlement_changes()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.role() in ('anon', 'authenticated') and (
    new.access_status is distinct from old.access_status
    or new.trial_start is distinct from old.trial_start
    or new.trial_end is distinct from old.trial_end
    or new.access_until is distinct from old.access_until
    or new.subscription_origin is distinct from old.subscription_origin
  ) then
    raise exception 'Campos de acesso só podem ser alterados pelo servidor';
  end if;
  return new;
end;
$$;
drop trigger if exists prevent_client_entitlement_changes on public.houses;
create trigger prevent_client_entitlement_changes
before update on public.houses
for each row execute function private.prevent_client_entitlement_changes();

-- New houses get the unused remainder of their account's first trial. Recreated
-- accounts and accounts that already joined a family do not get another trial.
create or replace function public.create_house_with_defaults(p_house_name text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_house_id uuid;
  v_claim private.trial_email_claims%rowtype;
  v_fingerprint text;
  v_today date := (now() at time zone 'America/Sao_Paulo')::date;
  v_status text := 'teste_expirado';
  v_start date;
  v_end date;
begin
  if auth.uid() is null then raise exception 'Usuário não autenticado'; end if;

  select private.email_fingerprint(email) into v_fingerprint
  from auth.users where id = auth.uid();

  select * into v_claim from private.trial_email_claims
  where email_fingerprint = v_fingerprint for update;

  if found then
    v_start := v_claim.trial_start;
    v_end := v_claim.trial_end;
    if not v_claim.trial_used and v_end >= v_today then v_status := 'em_teste'; end if;
  end if;

  insert into public.houses (
    name, owner_id, access_status, trial_start, trial_end, access_until, subscription_origin
  ) values (
    coalesce(nullif(trim(p_house_name), ''), 'Minha casa'), auth.uid(), v_status,
    coalesce(v_start, v_today), coalesce(v_end, v_today - 1),
    case when v_status = 'em_teste'
      then ((v_end + 1)::timestamp at time zone 'America/Sao_Paulo')
      else now() end,
    null
  ) returning id into v_house_id;

  insert into public.house_members (house_id, user_id, role, status)
  values (v_house_id, auth.uid(), 'admin', 'active');

  insert into public.entry_groups (house_id, name, kind, color, sort_order, is_default) values
    (v_house_id, 'Entrada', 'income', '#15803D', 10, true),
    (v_house_id, 'Casa', 'expense', '#1D4ED8', 20, true),
    (v_house_id, 'Cartão de crédito', 'expense', '#7C3AED', 30, true),
    (v_house_id, 'Moto/Carro', 'expense', '#EA580C', 40, true),
    (v_house_id, 'Porquinho', 'expense', '#0F766E', 50, true),
    (v_house_id, 'Outros', 'expense', '#64748B', 60, true);

  return v_house_id;
end;
$$;

revoke all on function public.create_house_with_defaults(text) from public, anon;
grant execute on function public.create_house_with_defaults(text) to authenticated;

-- Security-support operation; callable only by the server/service role, never the app.
create or replace function public.extend_house_trial(p_house_id uuid, p_new_trial_end date)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_new_trial_end is null then raise exception 'Informe a nova data final'; end if;
  update public.houses
    set trial_end = greatest(coalesce(trial_end, p_new_trial_end), p_new_trial_end),
        access_status = 'em_teste',
        access_until = ((greatest(coalesce(trial_end, p_new_trial_end), p_new_trial_end) + 1)::timestamp at time zone 'America/Sao_Paulo')
    where id = p_house_id;
  if not found then raise exception 'Casa não encontrada'; end if;
end;
$$;
revoke all on function public.extend_house_trial(uuid, date) from public, anon, authenticated;
grant execute on function public.extend_house_trial(uuid, date) to service_role;

-- Keep reads/export available, while server-side RLS blocks every financial write.
drop policy if exists entries_insert_member on public.entries;
create policy entries_insert_member on public.entries for insert to authenticated
  with check (public.house_write_allowed(house_id));
drop policy if exists entries_update_member on public.entries;
create policy entries_update_member on public.entries for update to authenticated
  using (public.house_write_allowed(house_id)) with check (public.house_write_allowed(house_id));
drop policy if exists entries_delete_member on public.entries;
create policy entries_delete_member on public.entries for delete to authenticated
  using (public.house_write_allowed(house_id));

drop policy if exists financial_cards_insert_member on public.financial_cards;
create policy financial_cards_insert_member on public.financial_cards for insert to authenticated
  with check (public.house_write_allowed(house_id));
drop policy if exists financial_cards_update_member on public.financial_cards;
create policy financial_cards_update_member on public.financial_cards for update to authenticated
  using (public.house_write_allowed(house_id)) with check (public.house_write_allowed(house_id));
drop policy if exists financial_cards_delete_admin on public.financial_cards;
create policy financial_cards_delete_admin on public.financial_cards for delete to authenticated
  using (public.is_house_admin(house_id) and public.house_write_allowed(house_id));

drop policy if exists goals_insert_member on public.goals;
create policy goals_insert_member on public.goals for insert to authenticated
  with check (public.house_write_allowed(house_id));
drop policy if exists goals_update_member on public.goals;
create policy goals_update_member on public.goals for update to authenticated
  using (public.house_write_allowed(house_id)) with check (public.house_write_allowed(house_id));
drop policy if exists goals_delete_admin on public.goals;
create policy goals_delete_admin on public.goals for delete to authenticated
  using (public.is_house_admin(house_id) and public.house_write_allowed(house_id));

drop policy if exists goal_movements_insert_member on public.goal_movements;
create policy goal_movements_insert_member on public.goal_movements for insert to authenticated
  with check (public.house_write_allowed(house_id));

drop policy if exists entry_groups_insert_admin on public.entry_groups;
create policy entry_groups_insert_admin on public.entry_groups for insert to authenticated
  with check (public.is_house_admin(house_id) and public.house_write_allowed(house_id));
drop policy if exists entry_groups_update_admin on public.entry_groups;
create policy entry_groups_update_admin on public.entry_groups for update to authenticated
  using (public.is_house_admin(house_id) and public.house_write_allowed(house_id))
  with check (public.is_house_admin(house_id) and public.house_write_allowed(house_id));
drop policy if exists entry_groups_delete_admin on public.entry_groups;
create policy entry_groups_delete_admin on public.entry_groups for delete to authenticated
  using (public.is_house_admin(house_id) and public.house_write_allowed(house_id));

grant execute on function public.get_house_access(uuid) to authenticated;

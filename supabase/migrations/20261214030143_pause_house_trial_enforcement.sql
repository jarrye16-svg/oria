-- Pause trial enforcement for households without a subscription.
-- Keep the recorded dates, claims, membership checks and subscription rules.
create function private.trial_access_paused(p_status text, p_origin text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(p_status in ('em_teste', 'teste_expirado') and p_origin is null, false);
$$;

revoke all on function private.trial_access_paused(text, text)
  from public, anon, authenticated;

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
        private.trial_access_paused(h.access_status, h.subscription_origin)
        or (private.access_status_at(h.access_status, h.trial_end, h.access_until, now()) = 'em_teste'
          and h.trial_end is not null
          and h.trial_end >= (now() at time zone 'America/Sao_Paulo')::date)
        or (private.access_status_at(h.access_status, h.trial_end, h.access_until, now()) in ('ativa', 'cancelada')
          and h.access_until > now())
      )
  );
$$;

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
    case when trial.paused then 'ativa' else trial.status end,
    case when not trial.paused then h.trial_start end,
    case when not trial.paused then h.trial_end end,
    case when not trial.paused then h.access_until end,
    h.subscription_origin,
    now(),
    case when not trial.paused and trial.status = 'em_teste' and h.trial_end is not null
      then greatest(0, h.trial_end - (now() at time zone 'America/Sao_Paulo')::date + 1)
      else null end,
    true,
    public.house_write_allowed(h.id)
  from public.houses h
  cross join lateral (
    select private.trial_access_paused(h.access_status, h.subscription_origin) as paused,
      private.access_status_at(h.access_status, h.trial_end, h.access_until, now()) as status
  ) trial
  where h.id = p_house_id;
end;
$$;

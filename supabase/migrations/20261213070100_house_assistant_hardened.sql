-- Alert choices belong to one member in one house. No rows are enabled by default.
create table public.house_attention_preferences (
  house_id uuid not null references public.houses(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  types text[] not null default '{}'
    check (cardinality(types) <= 5 and types <@ array['bills','statement','cardLimit','pattern','weekly']::text[]),
  primary key (house_id, user_id)
);
alter table public.house_attention_preferences enable row level security;
revoke all on public.house_attention_preferences from public, anon, authenticated;
grant select, insert, update on public.house_attention_preferences to authenticated;
create policy house_attention_own on public.house_attention_preferences
  for all to authenticated
  using (user_id = (select auth.uid()) and public.is_house_member(house_id))
  with check (user_id = (select auth.uid()) and public.is_house_member(house_id));

alter table private.family_push_events
  add column attention_type text,
  add column attention_day date;
create unique index family_push_attention_once on private.family_push_events
  (house_id, user_id, attention_type, attention_day) where attention_type is not null;

-- The same daily signals are evaluated for the eligible houses only.
create function private.enqueue_house_attention(p_today date)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer := 0;
  v_month date := date_trunc('month', p_today)::date;
  v_next date := (date_trunc('month', p_today) + interval '1 month')::date;
begin
  perform pg_advisory_xact_lock(hashtextextended('oria:attention:' || p_today::text, 0));
    with opt_in as materialized (
      select p.house_id, p.user_id, unnest(p.types) as kind
      from public.house_attention_preferences p
      join public.house_members m on m.house_id = p.house_id and m.user_id = p.user_id
      where m.status = 'active'
        and exists (select 1 from public.push_subscriptions s where s.user_id = p.user_id)
    ), eligible as (
      select distinct house_id from opt_in
    ), expenses as materialized (
      select e.house_id, e.card_id, e.group_id, e.amount, e.status, e.due_date, e.competence_month
      from public.entries e join eligible h on h.house_id = e.house_id
      where e.type = 'expense' and e.mode is distinct from 'income'
        and e.status not in ('ignored','canceled')
        and (e.competence_month >= (v_month - interval '3 months')::date
          or e.due_date between p_today and p_today + 1)
    ), invoice_totals as (
      select house_id, card_id, sum(amount) as amount,
        bool_or(status <> 'paid') as pending,
        bool_or(status <> 'paid' and due_date between p_today and p_today + 1) as due
      from expenses where competence_month = v_month and card_id is not null
      group by house_id, card_id
    ), category_months as (
      select house_id, group_id, competence_month, sum(amount) as total
      from expenses where competence_month <= v_month and group_id is not null
      group by house_id, group_id, competence_month
    ), historical as (
      select house_id, group_id, avg(total) as usual
      from category_months where competence_month < v_month
      group by house_id, group_id having count(*) >= 2
    ), signals as (
      select house_id, 'bills' as kind from expenses where card_id is null and status <> 'paid'
        and due_date between p_today and p_today + 1
      union
      select c.house_id, 'statement' from public.financial_cards c
        join eligible h on h.house_id = c.house_id
        left join invoice_totals i on i.house_id = c.house_id and i.card_id = c.id
        where c.is_active and (
          (c.closing_day is not null and
            (v_month + least(c.closing_day, extract(day from v_next - 1)::int) - 1)
            between p_today and p_today + 1)
          or i.due or (i.pending and c.due_day is not null and
            (v_month + least(c.due_day, extract(day from v_next - 1)::int) - 1)
            between p_today and p_today + 1))
      union
      select c.house_id, 'cardLimit' from public.financial_cards c
        join invoice_totals i on i.house_id = c.house_id and i.card_id = c.id
        where c.is_active and c.limit_amount > 0 and i.pending
          and i.amount >= c.limit_amount * 0.8
      union
      select c.house_id, 'pattern' from category_months c
        join historical h on h.house_id = c.house_id and h.group_id = c.group_id
        where c.competence_month = v_month and c.total >= h.usual * 1.25
          and c.total - h.usual >= 20
      union
      select house_id, 'weekly' from expenses where competence_month = v_month
        and extract(isodow from p_today) = 7
    )
    insert into private.family_push_events
      (house_id, user_id, title, body, attention_type, attention_day)
    select s.house_id, p.user_id, 'Oria · Sua casa',
      case s.kind
        when 'bills' then 'Há vencimentos próximos. Consulte a Home.'
        when 'statement' then 'Uma fatura merece atenção. Consulte a Home.'
        when 'cardLimit' then 'Confira a utilização do limite na Home.'
        when 'pattern' then 'O Vigia encontrou uma mudança no padrão de gastos.'
        else 'O resumo de domingo da casa está disponível.'
      end,
      s.kind, p_today
    from signals s join (select distinct house_id, user_id, kind from opt_in) p
      on p.house_id = s.house_id and p.kind = s.kind
    where case when not exists (
      select 1 from private.family_push_events e
      where e.house_id = s.house_id and e.user_id = p.user_id
        and e.attention_day = p_today and e.attention_type = s.kind
    ) then private.reserve_family_push_slot(s.house_id, p.user_id) else false end
    on conflict (house_id, user_id, attention_type, attention_day)
      where attention_type is not null do nothing;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;
revoke all on function private.enqueue_house_attention(date) from public, anon, authenticated;

-- Scheduled notifications are inspected again when the server claims them.
create or replace function private.can_deliver_family_push(p_event_id bigint, p_house_id uuid, p_user_id uuid)
returns boolean
language sql stable set search_path = ''
as $$
  select exists(select 1 from public.house_members m
      where m.house_id = p_house_id and m.user_id = p_user_id and m.status = 'active')
    and exists (
      select 1 from private.family_push_events e
      where e.id = p_event_id and (
        e.attention_type is null or exists (
          select 1 from public.house_attention_preferences p
          where p.house_id = p_house_id and p.user_id = p_user_id
            and e.attention_type = any(p.types)
        )
      )
    );
$$;


-- Rate limits are reserved by the trusted Edge Function after it validates the
-- caller's session. Neither callers nor the provider can mutate these tables.
create table private.house_assistant_quota (
  user_id uuid primary key references auth.users(id) on delete cascade,
  quota_day date not null,
  calls integer not null check (calls between 1 and 12)
);
create table private.house_assistant_global_quota (
  quota_day date primary key,
  calls integer not null check (calls between 1 and 100)
);
alter table private.house_assistant_quota enable row level security;
alter table private.house_assistant_global_quota enable row level security;
revoke all on private.house_assistant_quota, private.house_assistant_global_quota
  from public, anon, authenticated, service_role;

create function public.reserve_house_assistant_call(p_house_id uuid, p_user_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_day date := (statement_timestamp() at time zone 'America/Sao_Paulo')::date;
begin
  if not exists (select 1 from public.house_members m
    where m.house_id = p_house_id and m.user_id = p_user_id and m.status = 'active')
  then return 'not_allowed'; end if;
  insert into private.house_assistant_global_quota as q (quota_day, calls)
    values (v_day, 1) on conflict (quota_day) do update
    set calls = q.calls + 1 where q.calls < 100;
  if not found then return 'global_limit'; end if;
  insert into private.house_assistant_quota as q (user_id, quota_day, calls)
    values (p_user_id, v_day, 1)
    on conflict (user_id) do update set quota_day = v_day,
      calls = case when q.quota_day = v_day then q.calls + 1 else 1 end
      where q.quota_day <> v_day or q.calls < 12;
  if not found then raise sqlstate 'PFA01'; end if;
  return 'ok';
exception when sqlstate 'PFA01' then
  return 'account_limit';
end;
$$;
revoke all on function public.reserve_house_assistant_call(uuid, uuid) from public, anon, authenticated;
grant execute on function public.reserve_house_assistant_call(uuid, uuid) to service_role;


-- Members with write access may accept the assistant's fixed vocabulary.
-- Custom category administration remains under the existing admin policies.
create function public.ensure_assistant_expense_group(p_house_id uuid, p_name text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if auth.uid() is null or not public.house_write_allowed(p_house_id) then
    raise exception 'Acesso de escrita indisponível' using errcode = '42501';
  end if;
  if p_name is null or p_name not in ('Combustível', 'Energia', 'Mercado', 'Farmácia', 'Restaurantes', 'Transporte') then
    raise exception 'Sugestão de categoria inválida' using errcode = '22023';
  end if;
  insert into public.entry_groups (house_id, name, kind, color, sort_order)
  values (p_house_id, p_name, 'expense', '#1D4ED8', 999)
  on conflict (house_id, name) do nothing returning id into v_id;
  if v_id is null then
    select id into v_id from public.entry_groups
    where house_id = p_house_id and name = p_name and kind = 'expense';
  end if;
  return v_id;
end;
$$;
revoke all on function public.ensure_assistant_expense_group(uuid, text) from public, anon, authenticated;
grant execute on function public.ensure_assistant_expense_group(uuid, text) to authenticated;


-- Share only the selected month. Report amounts stay under the existing entries RLS.
create table public.house_shared_report_months (
  house_id uuid primary key references public.houses(id) on delete cascade,
  report_month date not null check (extract(day from report_month) = 1)
);
alter table public.house_shared_report_months enable row level security;
revoke all on public.house_shared_report_months from public, anon, authenticated;
grant select, insert, update on public.house_shared_report_months to authenticated;
create policy house_shared_report_read_member on public.house_shared_report_months
  for select to authenticated using (public.is_house_member(house_id));
create policy house_shared_report_insert_admin on public.house_shared_report_months
  for insert to authenticated with check (public.is_house_admin(house_id));
create policy house_shared_report_update_admin on public.house_shared_report_months
  for update to authenticated using (public.is_house_admin(house_id))
  with check (public.is_house_admin(house_id));

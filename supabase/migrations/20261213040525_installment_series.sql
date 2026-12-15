begin;
alter table public.entries add column installment_series_id uuid;
create index entries_house_installment_series_idx on public.entries
  (house_id, installment_series_id) where installment_series_id is not null;
notify pgrst, 'reload schema';
commit;

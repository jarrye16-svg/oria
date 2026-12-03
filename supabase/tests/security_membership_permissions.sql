-- Verifies direct table writes are unavailable after migration 0026.
-- Membership mutations must use the RPCs that validate join tokens and roles.
begin;

do $$
begin
  if has_table_privilege('authenticated', 'public.house_members', 'INSERT') then
    raise exception 'Security regression: authenticated can insert house_members directly';
  end if;
  if has_table_privilege('authenticated', 'public.house_members', 'UPDATE') then
    raise exception 'Security regression: authenticated can update house_members directly';
  end if;
  if has_table_privilege('authenticated', 'public.house_members', 'DELETE') then
    raise exception 'Security regression: authenticated can delete house_members directly';
  end if;
  if has_table_privilege('anon', 'public.house_members', 'SELECT') then
    raise exception 'Security regression: anon can read house_members';
  end if;
  if not has_table_privilege('authenticated', 'public.house_members', 'SELECT') then
    raise exception 'Compatibility regression: authenticated lost house_members read access';
  end if;
end;
$$;

rollback;

select 'PASS: house membership writes are restricted to validated RPCs.' as result;

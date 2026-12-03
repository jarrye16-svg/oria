-- Pin trigger function name resolution to pg_catalog.
-- Both functions reference built-ins or schema-qualified application objects,
-- so an empty search_path is safe and prevents object shadowing.
begin;

alter function public.set_updated_at()
  set search_path = '';

alter function public.validate_entry_group()
  set search_path = '';

commit;

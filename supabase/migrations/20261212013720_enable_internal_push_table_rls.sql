-- Mirrors migration 20261212013720 already applied to production.
-- Keep both internal push tables inaccessible to browser roles.
alter table private.family_push_events enable row level security;
alter table private.web_push_config enable row level security;

-- Membership writes must go through the RPCs that validate invitations,
-- join codes, and administrator safeguards. Direct table writes let a user
-- add themselves to a house by UUID and bypass those checks.
begin;

revoke all on table public.house_members from public, anon, authenticated;
grant select on table public.house_members to authenticated;

drop policy if exists "house_members_insert_admin_or_self_owner"
  on public.house_members;
drop policy if exists "house_members_update_admin"
  on public.house_members;

notify pgrst, 'reload schema';
commit;

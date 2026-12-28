-- Remove redundant permissive SELECT policies.
-- Each removed rule is fully covered by the remaining policy named in its comment;
-- this reduces duplicate policy evaluation without broadening or narrowing access.
drop policy if exists paysaathi_admin_read_profiles_lookup_v2 on public.ps_profiles;
-- admin read all profiles is covered by paysaathi_admin_read_profiles_lookup_v3.

drop policy if exists "admin reads all agent activity" on public.ps_agent_activity;
-- Admins can read agent activity has the identical is_paysaathi_admin() predicate.

drop policy if exists "admin reads all agent presence" on public.ps_agent_presence;
-- Admins can read agent presence has the identical is_paysaathi_admin() predicate.

drop policy if exists "admin read all ticket messages" on public.ps_ticket_messages;
-- ps_support_message_read already grants admins access, and also scopes customer/agent reads.

drop policy if exists "admin read all tickets" on public.ps_tickets;
-- ps_support_ticket_read already grants admins access, and also scopes customer/agent reads.

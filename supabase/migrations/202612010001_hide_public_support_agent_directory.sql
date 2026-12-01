-- Privacy: customer-facing clients must not enumerate support-agent identities.
-- Admin tools read agent records through their separate admin-authorized profile policies.
begin;
revoke all on function public.paysaathi_get_public_support_agents() from public;
revoke all on function public.paysaathi_get_public_support_agents() from anon;
revoke all on function public.paysaathi_get_public_support_agents() from authenticated;
commit;
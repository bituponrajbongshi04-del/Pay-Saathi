-- Keep the trigger function's built-ins ahead of application schemas.
alter function public.paysaathi_reject_signup_during_maintenance()
set search_path = pg_catalog, public;

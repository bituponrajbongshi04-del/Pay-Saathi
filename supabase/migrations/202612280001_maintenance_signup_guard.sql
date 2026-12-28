-- Prevent direct Supabase Auth signups while PaySaathi maintenance mode is enabled.
-- This complements the early client-side gate; it does not disable existing-user login.
create or replace function public.paysaathi_reject_signup_during_maintenance()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $function$
declare
  v_maintenance boolean := false;
  v_request_role text := coalesce(current_setting('request.jwt.claim.role', true), '');
begin
  if v_request_role = 'service_role' then
    return new;
  end if;

  select coalesce((setting_value #>> '{}')::boolean, false)
    into v_maintenance
    from public.paysaathi_site_settings
   where setting_key = 'maintenance_mode';

  if coalesce(v_maintenance, false) then
    raise exception 'PaySaathi is temporarily unavailable for new registrations.'
      using errcode = 'P0001';
  end if;

  return new;
end;
$function$;

revoke all on function public.paysaathi_reject_signup_during_maintenance() from public, anon, authenticated;

create trigger ps_block_signup_during_maintenance
before insert on auth.users
for each row
execute function public.paysaathi_reject_signup_during_maintenance();

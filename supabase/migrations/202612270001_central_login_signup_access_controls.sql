-- Central customer access controls for PaySaathi login and signup.
-- Defaults preserve current availability; platform admins can always reach Admin Login.
create or replace function public.paysaathi_admin_set_site_setting(p_key text, p_value jsonb)
returns boolean
language plpgsql
security definer
set search_path = public
as $function$
begin
  if not coalesce(public.is_paysaathi_admin(), false) then
    raise exception 'Admin access required' using errcode = '42501';
  end if;
  if p_key not in (
    'maintenance_mode','maintenance_message',
    'login_enabled','login_message','signup_enabled','signup_message',
    'site_announcement','site_notification',
    'support_email','dashboard_banner_text','dashboard_banner_image_url'
  ) then
    raise exception 'Unsupported setting key';
  end if;
  if p_key in ('maintenance_mode','login_enabled','signup_enabled') then
    if jsonb_typeof(p_value) <> 'boolean' then
      raise exception '% must be true or false', p_key;
    end if;
  else
    if jsonb_typeof(p_value) <> 'string' or length(p_value #>> '{}') > 500 then
      raise exception 'Setting must be text of 500 characters or fewer';
    end if;
  end if;
  insert into public.paysaathi_site_settings(setting_key,setting_value,updated_at,updated_by)
  values (p_key,p_value,now(),auth.uid())
  on conflict (setting_key) do update set
    setting_value=excluded.setting_value,updated_at=now(),updated_by=auth.uid();
  return true;
end;
$function$;

create or replace function public.paysaathi_get_public_site_status()
returns jsonb
language sql
stable
security definer
set search_path = public
as $function$
  select jsonb_build_object(
    'maintenance_mode', coalesce((select (setting_value #>> '{}')::boolean from public.paysaathi_site_settings where setting_key='maintenance_mode'),false),
    'maintenance_message', coalesce((select setting_value #>> '{}' from public.paysaathi_site_settings where setting_key='maintenance_message'),'PaySaathi is under maintenance. Please check back shortly.'),
    'login_enabled', coalesce((select (setting_value #>> '{}')::boolean from public.paysaathi_site_settings where setting_key='login_enabled'),true),
    'login_message', coalesce((select setting_value #>> '{}' from public.paysaathi_site_settings where setting_key='login_message'),'Customer login is temporarily unavailable. Please try again shortly.'),
    'signup_enabled', coalesce((select (setting_value #>> '{}')::boolean from public.paysaathi_site_settings where setting_key='signup_enabled'),true),
    'signup_message', coalesce((select setting_value #>> '{}' from public.paysaathi_site_settings where setting_key='signup_message'),'New registrations are temporarily unavailable. Please try again shortly.'),
    'site_announcement', coalesce((select setting_value #>> '{}' from public.paysaathi_site_settings where setting_key='site_announcement'),''),
    'site_notification', coalesce((select setting_value #>> '{}' from public.paysaathi_site_settings where setting_key='site_notification'),''),
    'dashboard_banner_text', coalesce((select setting_value #>> '{}' from public.paysaathi_site_settings where setting_key='dashboard_banner_text'),'Explore your available services and check announcements for the latest updates.'),
    'dashboard_banner_image_url', coalesce((select setting_value #>> '{}' from public.paysaathi_site_settings where setting_key='dashboard_banner_image_url'),''),
    'support_email', coalesce((select setting_value #>> '{}' from public.paysaathi_site_settings where setting_key='support_email'),'')
  );
$function$;

revoke all on function public.paysaathi_get_public_site_status() from public;
grant execute on function public.paysaathi_get_public_site_status() to anon, authenticated, service_role;
revoke all on function public.paysaathi_admin_set_site_setting(text,jsonb) from public, anon;
grant execute on function public.paysaathi_admin_set_site_setting(text,jsonb) to authenticated, service_role;

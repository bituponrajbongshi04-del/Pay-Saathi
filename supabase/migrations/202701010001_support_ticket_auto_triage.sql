-- Safe automatic ticket triage for Veqrivo support.
-- Sensitive and unknown issues remain in the human agent queue. Low-risk requests
-- receive safe guidance and remain open until the customer confirms or replies.

alter table public.ps_tickets
  add column if not exists triage_category text not null default 'unreviewed',
  add column if not exists triage_priority text not null default 'normal',
  add column if not exists triage_status text not null default 'pending',
  add column if not exists triage_response text,
  add column if not exists triage_processed_at timestamptz;

alter table public.ps_tickets
  drop constraint if exists ps_tickets_triage_priority_check,
  add constraint ps_tickets_triage_priority_check check (triage_priority in ('low','normal','high','urgent')),
  drop constraint if exists ps_tickets_triage_status_check,
  add constraint ps_tickets_triage_status_check check (triage_status in ('pending','self_service','needs_agent','escalated','disabled'));

create index if not exists ps_tickets_triage_queue_idx
  on public.ps_tickets (triage_status, triage_priority, created_at desc);

insert into public.paysaathi_site_settings(setting_key,setting_value,updated_at)
values ('support_auto_triage_enabled','true'::jsonb,now())
on conflict (setting_key) do nothing;

create or replace function public.paysaathi_admin_set_site_setting(p_key text, p_value jsonb)
returns boolean language plpgsql security definer set search_path to 'public'
as $function$
declare is_bool boolean;
begin
 if not coalesce(public.is_paysaathi_admin(),false) then raise exception 'Admin access required' using errcode='42501'; end if;
 if p_key not in (
  'maintenance_mode','maintenance_message','login_enabled','login_message','signup_enabled','signup_message',
  'site_announcement','site_notification','support_email','dashboard_banner_text','dashboard_banner_image_url',
  'promo_enabled','promo_show_signup','promo_show_login','promo_show_home',
  'promo_headline','promo_description','promo_cta_text','promo_cta_url','promo_desktop_image_url','promo_mobile_image_url',
  'promo_desktop_fit','promo_mobile_fit','promo_desktop_crop_x','promo_desktop_crop_y','promo_mobile_crop_x','promo_mobile_crop_y',
  'support_auto_triage_enabled'
 ) then raise exception 'Unsupported setting key'; end if;
 is_bool := p_key in ('maintenance_mode','login_enabled','signup_enabled','promo_enabled','promo_show_signup','promo_show_login','promo_show_home','support_auto_triage_enabled');
 if is_bool then
  if jsonb_typeof(p_value)<>'boolean' then raise exception '% must be true or false',p_key; end if;
 else
  if jsonb_typeof(p_value)<>'string' or length(p_value#>>'{}')>500 then raise exception 'Setting must be text of 500 characters or fewer'; end if;
 end if;
 if p_key in ('promo_desktop_fit','promo_mobile_fit') and p_value#>>'{}' not in ('fit','fill','crop') then raise exception 'Image display mode must be fit, fill or crop'; end if;
 if p_key in ('promo_desktop_crop_x','promo_desktop_crop_y','promo_mobile_crop_x','promo_mobile_crop_y')
    and ((p_value#>>'{}') !~ '^([0-9]|[1-9][0-9]|100)$') then raise exception 'Crop position must be between 0 and 100'; end if;
 if p_key='promo_cta_url' and length(p_value#>>'{}')>0 and (p_value#>>'{}') !~* '^(https://|/|[a-z0-9_-]+\.html([?#].*)?)' then raise exception 'Promo button URL must be an HTTPS link or a PaySaathi page path'; end if;
 insert into public.paysaathi_site_settings(setting_key,setting_value,updated_at,updated_by)
 values(p_key,p_value,now(),auth.uid())
 on conflict(setting_key) do update set setting_value=excluded.setting_value,updated_at=now(),updated_by=auth.uid();
 return true;
end;
$function$;

create or replace function public.paysaathi_get_public_site_status()
returns jsonb language sql stable security definer set search_path to 'public'
as $function$
 select jsonb_build_object(
  'maintenance_mode',coalesce((select (setting_value#>>'{}')::boolean from public.paysaathi_site_settings where setting_key='maintenance_mode'),false),
  'maintenance_message',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='maintenance_message'),'PaySaathi is under maintenance. Please check back shortly.'),
  'login_enabled',coalesce((select (setting_value#>>'{}')::boolean from public.paysaathi_site_settings where setting_key='login_enabled'),true),
  'login_message',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='login_message'),'Customer login is temporarily unavailable. Please try again shortly.'),
  'signup_enabled',coalesce((select (setting_value#>>'{}')::boolean from public.paysaathi_site_settings where setting_key='signup_enabled'),true),
  'signup_message',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='signup_message'),'New registrations are temporarily unavailable. Please try again shortly.'),
  'site_announcement',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='site_announcement'),''),
  'site_notification',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='site_notification'),''),
  'dashboard_banner_text',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='dashboard_banner_text'),'Explore your available services and check announcements for the latest updates.'),
  'dashboard_banner_image_url',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='dashboard_banner_image_url'),''),
  'support_email',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='support_email'),''),
  'support_auto_triage_enabled',coalesce((select (setting_value#>>'{}')::boolean from public.paysaathi_site_settings where setting_key='support_auto_triage_enabled'),true),
  'promo_enabled',coalesce((select (setting_value#>>'{}')::boolean from public.paysaathi_site_settings where setting_key='promo_enabled'),false),
  'promo_show_signup',coalesce((select (setting_value#>>'{}')::boolean from public.paysaathi_site_settings where setting_key='promo_show_signup'),true),
  'promo_show_login',coalesce((select (setting_value#>>'{}')::boolean from public.paysaathi_site_settings where setting_key='promo_show_login'),true),
  'promo_show_home',coalesce((select (setting_value#>>'{}')::boolean from public.paysaathi_site_settings where setting_key='promo_show_home'),true),
  'promo_headline',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='promo_headline'),'Your business. Your services. One Saathi.'),
  'promo_description',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='promo_description'),'Discover convenient digital services with PaySaathi.'),
  'promo_cta_text',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='promo_cta_text'),'Explore services'),
  'promo_cta_url',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='promo_cta_url'),'index.html#services'),
  'promo_desktop_image_url',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='promo_desktop_image_url'),''),
  'promo_mobile_image_url',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='promo_mobile_image_url'),''),
  'promo_desktop_fit',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='promo_desktop_fit'),'fit'),
  'promo_mobile_fit',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='promo_mobile_fit'),'fit'),
  'promo_desktop_crop_x',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='promo_desktop_crop_x'),'50'),
  'promo_desktop_crop_y',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='promo_desktop_crop_y'),'50'),
  'promo_mobile_crop_x',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='promo_mobile_crop_x'),'50'),
  'promo_mobile_crop_y',coalesce((select setting_value#>>'{}' from public.paysaathi_site_settings where setting_key='promo_mobile_crop_y'),'50')
 );
$function$;

-- Admin-managed customer dashboard home banner text and optional image.
CREATE OR REPLACE FUNCTION public.paysaathi_admin_set_site_setting(p_key text, p_value jsonb)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT COALESCE(public.is_paysaathi_admin(), false) THEN
    RAISE EXCEPTION 'Admin access required' USING errcode = '42501';
  END IF;
  IF p_key NOT IN (
    'maintenance_mode','maintenance_message','site_announcement','site_notification',
    'support_email','dashboard_banner_text','dashboard_banner_image_url'
  ) THEN
    RAISE EXCEPTION 'Unsupported setting key';
  END IF;
  IF p_key = 'maintenance_mode' AND jsonb_typeof(p_value) <> 'boolean' THEN
    RAISE EXCEPTION 'maintenance_mode must be true or false';
  END IF;
  IF p_key <> 'maintenance_mode' AND (
    jsonb_typeof(p_value) <> 'string' OR length(p_value #>> '{}') > 500
  ) THEN
    RAISE EXCEPTION 'Setting must be text of 500 characters or fewer';
  END IF;
  INSERT INTO public.paysaathi_site_settings(setting_key,setting_value,updated_at,updated_by)
  VALUES (p_key,p_value,now(),auth.uid())
  ON CONFLICT (setting_key) DO UPDATE SET
    setting_value=excluded.setting_value,updated_at=now(),updated_by=auth.uid();
  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.paysaathi_get_public_site_status()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
  SELECT jsonb_build_object(
    'maintenance_mode', COALESCE((SELECT (setting_value #>> '{}')::boolean FROM public.paysaathi_site_settings WHERE setting_key='maintenance_mode'),false),
    'maintenance_message', COALESCE((SELECT setting_value #>> '{}' FROM public.paysaathi_site_settings WHERE setting_key='maintenance_message'),'PaySaathi is under maintenance. Please check back shortly.'),
    'site_announcement', COALESCE((SELECT setting_value #>> '{}' FROM public.paysaathi_site_settings WHERE setting_key='site_announcement'),''),
    'site_notification', COALESCE((SELECT setting_value #>> '{}' FROM public.paysaathi_site_settings WHERE setting_key='site_notification'),''),
    'dashboard_banner_text', COALESCE((SELECT setting_value #>> '{}' FROM public.paysaathi_site_settings WHERE setting_key='dashboard_banner_text'),'Explore your available services and check announcements for the latest updates.'),
    'dashboard_banner_image_url', COALESCE((SELECT setting_value #>> '{}' FROM public.paysaathi_site_settings WHERE setting_key='dashboard_banner_image_url'),''),
    'support_email', COALESCE((SELECT setting_value #>> '{}' FROM public.paysaathi_site_settings WHERE setting_key='support_email'),'')
  );
$function$;

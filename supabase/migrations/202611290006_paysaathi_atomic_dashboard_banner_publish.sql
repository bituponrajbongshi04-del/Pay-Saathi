-- Publish dashboard banner text and image together so a partial save cannot leave mismatched settings.
create or replace function public.paysaathi_admin_publish_dashboard_banner(
  p_text text,
  p_image_url text
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_text text := trim(coalesce(p_text, ''));
  v_image text := trim(coalesce(p_image_url, ''));
begin
  if auth.uid() is null or not coalesce(public.is_paysaathi_admin(), false) then
    raise exception 'Admin access required' using errcode = '42501';
  end if;
  if v_text = '' then
    raise exception 'Enter a banner message before publishing.' using errcode = '22023';
  end if;
  if length(v_text) > 500 then
    raise exception 'Banner message must be 500 characters or fewer.' using errcode = '22023';
  end if;
  if length(v_image) > 500 then
    raise exception 'Banner image URL must be 500 characters or fewer.' using errcode = '22023';
  end if;
  if v_image <> '' and v_image !~* '^https?://' then
    raise exception 'Banner image must use a public HTTP or HTTPS URL.' using errcode = '22023';
  end if;

  insert into public.paysaathi_site_settings(setting_key, setting_value, updated_at, updated_by)
  values
    ('dashboard_banner_text', to_jsonb(v_text), now(), auth.uid()),
    ('dashboard_banner_image_url', to_jsonb(v_image), now(), auth.uid())
  on conflict (setting_key) do update
    set setting_value = excluded.setting_value,
        updated_at = now(),
        updated_by = auth.uid();

  return true;
end;
$$;

revoke all on function public.paysaathi_admin_publish_dashboard_banner(text, text) from public, anon;
grant execute on function public.paysaathi_admin_publish_dashboard_banner(text, text) to authenticated;

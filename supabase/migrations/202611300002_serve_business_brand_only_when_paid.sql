-- Do not serve a paid tenant brand on shared or custom hosts after its entitlement expires.
create or replace function public.ps_tenant_get_my_branding()
returns jsonb language sql stable security definer
set search_path to 'public', 'pg_temp'
as $function$
  select to_jsonb(b)
  from public.ps_tenant_branding b
  join public.ps_tenant_subscriptions s on s.tenant_id = b.tenant_id
  where b.tenant_id = public.ps_current_tenant_id()
    and s.status = 'active'
    and s.plan_key in ('growth', 'enterprise', 'legacy')
    and coalesce((s.features->>'white_label')::boolean, false) is true;
$function$;

create or replace function public.ps_tenant_get_public_branding(p_hostname text default null)
returns jsonb language sql stable security definer
set search_path to 'public', 'pg_temp'
as $function$
  select jsonb_build_object(
    'brand_name', b.brand_name, 'tagline', b.tagline, 'logo_url', b.logo_url,
    'favicon_url', b.favicon_url, 'primary_color', b.primary_color,
    'accent_color', b.accent_color, 'support_email', b.support_email,
    'support_phone', b.support_phone, 'support_whatsapp', b.support_whatsapp,
    'footer_text', b.footer_text, 'hide_platform_branding', b.hide_platform_branding
  )
  from public.ps_tenant_domains d
  join public.ps_tenants t on t.id = d.tenant_id and t.status = 'active'
  join public.ps_tenant_subscriptions s on s.tenant_id = t.id
    and s.status = 'active' and s.plan_key = 'enterprise'
    and coalesce((s.features->>'custom_domain')::boolean, false) is true
  join public.ps_tenant_branding b on b.tenant_id = t.id
  where d.hostname = lower(trim(coalesce(p_hostname,'')))
    and d.status = 'verified'
  limit 1;
$function$;

revoke all on function public.ps_tenant_get_my_branding() from public;
grant execute on function public.ps_tenant_get_my_branding() to authenticated;
revoke all on function public.ps_tenant_get_public_branding(text) from public;
grant execute on function public.ps_tenant_get_public_branding(text) to anon, authenticated;

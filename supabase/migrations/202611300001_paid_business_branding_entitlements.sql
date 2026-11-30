-- Paid white-label entitlements are enforced in Postgres, not only in the browser.
create or replace function public.ps_tenant_update_my_branding(p_payload jsonb)
returns jsonb language plpgsql security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_tenant uuid;
  v_brand public.ps_tenant_branding;
  v_features jsonb;
  v_plan text;
  v_status text;
begin
  v_tenant := public.ps_current_tenant_id();
  if v_tenant is null or not public.ps_is_tenant_admin(v_tenant) then
    raise exception 'Tenant administrator access required' using errcode = '42501';
  end if;

  select s.features, s.plan_key, s.status
    into v_features, v_plan, v_status
  from public.ps_tenant_subscriptions s
  where s.tenant_id = v_tenant;

  if not found or v_status <> 'active'
     or v_plan not in ('growth', 'enterprise', 'legacy')
     or coalesce((v_features->>'white_label')::boolean, false) is not true then
    raise exception 'Brand customization is locked. Activate a paid Growth or Enterprise plan first.' using errcode = '42501';
  end if;

  if jsonb_typeof(coalesce(p_payload, '{}'::jsonb)) <> 'object' then
    raise exception 'Branding payload must be an object' using errcode = '22023';
  end if;
  if p_payload ? 'brand_name' and length(trim(p_payload->>'brand_name')) not between 2 and 80 then
    raise exception 'Brand name must contain 2 to 80 characters' using errcode = '22023';
  end if;
  if p_payload ? 'primary_color' and coalesce(p_payload->>'primary_color','') !~ '^#[0-9A-Fa-f]{6}$' then
    raise exception 'Invalid primary colour' using errcode = '22023';
  end if;
  if p_payload ? 'accent_color' and coalesce(p_payload->>'accent_color','') !~ '^#[0-9A-Fa-f]{6}$' then
    raise exception 'Invalid accent colour' using errcode = '22023';
  end if;
  if p_payload ? 'logo_url' and nullif(trim(p_payload->>'logo_url'),'') is not null
     and p_payload->>'logo_url' !~ '^https://[^[:space:]]+$' then
    raise exception 'Logo URL must use HTTPS' using errcode = '22023';
  end if;
  if p_payload ? 'favicon_url' and nullif(trim(p_payload->>'favicon_url'),'') is not null
     and p_payload->>'favicon_url' !~ '^https://[^[:space:]]+$' then
    raise exception 'Favicon URL must use HTTPS' using errcode = '22023';
  end if;
  if coalesce((p_payload->>'hide_platform_branding')::boolean, false)
     and (v_plan not in ('enterprise', 'legacy')
          or coalesce((v_features->>'white_label')::boolean, false) is not true) then
    raise exception 'Removing PaySaathi platform branding requires the Enterprise plan.' using errcode = '42501';
  end if;

  insert into public.ps_tenant_branding(
    tenant_id, brand_name, tagline, logo_url, favicon_url, primary_color, accent_color,
    support_email, support_phone, support_whatsapp, footer_text, hide_platform_branding,
    updated_by, updated_at
  )
  values (
    v_tenant,
    coalesce(nullif(trim(p_payload->>'brand_name'),''),'PaySaathi'),
    nullif(trim(p_payload->>'tagline'),''),
    nullif(trim(p_payload->>'logo_url'),''),
    nullif(trim(p_payload->>'favicon_url'),''),
    coalesce(p_payload->>'primary_color','#087fca'),
    coalesce(p_payload->>'accent_color','#36c5ed'),
    nullif(trim(p_payload->>'support_email'),''),
    nullif(trim(p_payload->>'support_phone'),''),
    nullif(trim(p_payload->>'support_whatsapp'),''),
    nullif(trim(p_payload->>'footer_text'),''),
    coalesce((p_payload->>'hide_platform_branding')::boolean,false),
    auth.uid(), now()
  )
  on conflict(tenant_id) do update set
    brand_name=excluded.brand_name, tagline=excluded.tagline, logo_url=excluded.logo_url,
    favicon_url=excluded.favicon_url, primary_color=excluded.primary_color, accent_color=excluded.accent_color,
    support_email=excluded.support_email, support_phone=excluded.support_phone,
    support_whatsapp=excluded.support_whatsapp, footer_text=excluded.footer_text,
    hide_platform_branding=excluded.hide_platform_branding, updated_by=auth.uid(), updated_at=now()
  returning * into v_brand;

  insert into public.ps_tenant_audit_log(tenant_id,actor_id,action,target_type,target_id)
  values(v_tenant,auth.uid(),'tenant.branding.updated','branding',v_tenant::text);
  return to_jsonb(v_brand);
end;
$function$;

create or replace function public.ps_platform_update_subscription(
  p_tenant_id uuid, p_plan_key text, p_status text, p_max_users integer,
  p_period_end timestamp with time zone default null
)
returns boolean language plpgsql security definer set search_path to ''
as $function$
declare
  v_plan text := lower(trim(coalesce(p_plan_key,'')));
  v_status text := lower(trim(coalesce(p_status,'')));
  v_features jsonb;
begin
  if auth.uid() is null or not public.is_paysaathi_admin() then
    raise exception 'Platform administrator access required' using errcode='42501';
  end if;
  if v_plan not in ('starter','growth','enterprise','legacy') then
    raise exception 'Invalid plan. Choose Starter, Growth, Enterprise or existing Legacy.' using errcode='22023';
  end if;
  if v_status not in ('trial','active','past_due','suspended','cancelled') then
    raise exception 'Invalid subscription status.' using errcode='22023';
  end if;
  if p_max_users is null or p_max_users < 1 or p_max_users > 100000 then
    raise exception 'Maximum users must be between 1 and 100000.' using errcode='22023';
  end if;
  if not exists(select 1 from public.ps_tenants t where t.id=p_tenant_id) then
    raise exception 'Business workspace not found.' using errcode='P0002';
  end if;
  case v_plan
    when 'starter' then v_features := '{"white_label":false,"custom_domain":false,"api_access":false}'::jsonb;
    when 'growth' then v_features := '{"white_label":true,"custom_domain":false,"api_access":false}'::jsonb;
    when 'enterprise' then v_features := '{"white_label":true,"custom_domain":true,"api_access":true}'::jsonb;
    else v_features := null;
  end case;
  update public.ps_tenant_subscriptions
  set plan_key=v_plan, status=v_status, max_users=p_max_users,
      features=case when v_plan='legacy' then features else v_features end,
      current_period_end=p_period_end,
      current_period_start=case when v_status='active' and current_period_start is null then now() else current_period_start end,
      trial_ends_at=case when v_status='trial' then coalesce(p_period_end,trial_ends_at) else trial_ends_at end,
      updated_at=now()
  where tenant_id=p_tenant_id;
  if not found then raise exception 'Subscription record not found for this workspace.' using errcode='P0002'; end if;
  insert into public.ps_tenant_audit_log(tenant_id,actor_id,action,target_type,target_id,metadata)
  values(p_tenant_id,auth.uid(),'platform.subscription.updated','subscription',p_tenant_id::text,
    jsonb_build_object('plan_key',v_plan,'status',v_status,'max_users',p_max_users,'period_end',p_period_end));
  return true;
end;
$function$;

revoke all on function public.ps_tenant_update_my_branding(jsonb) from public;
grant execute on function public.ps_tenant_update_my_branding(jsonb) to authenticated;
revoke all on function public.ps_platform_update_subscription(uuid,text,text,integer,timestamp with time zone) from public;
grant execute on function public.ps_platform_update_subscription(uuid,text,text,integer,timestamp with time zone) to authenticated;

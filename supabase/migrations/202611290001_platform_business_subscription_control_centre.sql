-- Platform-owner-only business workspace and subscription control centre.
-- Subscription changes here are administrative metadata only; no payment is captured or verified.

create or replace function public.ps_platform_list_businesses()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_result jsonb;
begin
  if auth.uid() is null or not public.is_paysaathi_admin() then
    raise exception 'Platform administrator access required' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(x.item order by x.created_at desc), '[]'::jsonb)
  into v_result
  from (
    select t.created_at,
      jsonb_build_object(
        'tenant_id', t.id,
        'name', t.name,
        'slug', t.slug,
        'tenant_status', t.status,
        'created_at', t.created_at,
        'owner_name', coalesce(nullif(p.full_name, ''), u.email, 'Business owner'),
        'owner_email', u.email,
        'plan_key', s.plan_key,
        'subscription_status', s.status,
        'trial_ends_at', s.trial_ends_at,
        'period_start', s.current_period_start,
        'period_end', s.current_period_end,
        'max_users', s.max_users,
        'member_count', (select count(*) from public.ps_tenant_memberships m where m.tenant_id=t.id and m.status in ('active','invited')),
        'domain_count', (select count(*) from public.ps_tenant_domains d where d.tenant_id=t.id)
      ) as item
    from public.ps_tenants t
    left join public.ps_tenant_subscriptions s on s.tenant_id=t.id
    left join lateral (
      select m.user_id
      from public.ps_tenant_memberships m
      where m.tenant_id=t.id and m.role='owner' and m.status='active'
      order by m.created_at asc limit 1
    ) owner_link on true
    left join auth.users u on u.id=owner_link.user_id
    left join public.ps_profiles p on p.id=owner_link.user_id
  ) x;
  return v_result;
end;
$$;

create or replace function public.ps_platform_update_subscription(
  p_tenant_id uuid,
  p_plan_key text,
  p_status text,
  p_max_users integer,
  p_period_end timestamptz default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare v_plan text := lower(trim(coalesce(p_plan_key,'')));
declare v_status text := lower(trim(coalesce(p_status,'')));
begin
  if auth.uid() is null or not public.is_paysaathi_admin() then
    raise exception 'Platform administrator access required' using errcode = '42501';
  end if;
  if v_plan not in ('starter','growth','enterprise') then
    raise exception 'Invalid plan. Choose Starter, Growth or Enterprise.' using errcode = '22023';
  end if;
  if v_status not in ('trial','active','past_due','suspended','cancelled') then
    raise exception 'Invalid subscription status.' using errcode = '22023';
  end if;
  if p_max_users is null or p_max_users < 1 or p_max_users > 100000 then
    raise exception 'Maximum users must be between 1 and 100000.' using errcode = '22023';
  end if;
  if not exists(select 1 from public.ps_tenants t where t.id=p_tenant_id) then
    raise exception 'Business workspace not found.' using errcode = 'P0002';
  end if;

  update public.ps_tenant_subscriptions
  set plan_key=v_plan,
      status=v_status,
      max_users=p_max_users,
      current_period_end=p_period_end,
      current_period_start=case when v_status='active' and current_period_start is null then now() else current_period_start end,
      trial_ends_at=case when v_status='trial' then coalesce(p_period_end,trial_ends_at) else trial_ends_at end,
      updated_at=now()
  where tenant_id=p_tenant_id;

  if not found then
    raise exception 'Subscription record not found for this workspace.' using errcode = 'P0002';
  end if;

  insert into public.ps_tenant_audit_log(tenant_id,actor_id,action,target_type,target_id,metadata)
  values(p_tenant_id,auth.uid(),'platform.subscription.updated','subscription',p_tenant_id::text,
    jsonb_build_object('plan_key',v_plan,'status',v_status,'max_users',p_max_users,'period_end',p_period_end));
  return true;
end;
$$;

revoke all on function public.ps_platform_list_businesses() from public, anon;
revoke all on function public.ps_platform_update_subscription(uuid,text,text,integer,timestamptz) from public, anon;
grant execute on function public.ps_platform_list_businesses() to authenticated;
grant execute on function public.ps_platform_update_subscription(uuid,text,text,integer,timestamptz) to authenticated;

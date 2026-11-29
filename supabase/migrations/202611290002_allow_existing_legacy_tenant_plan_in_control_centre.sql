-- Preserve management support for the existing legacy platform tenant.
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
  if v_plan not in ('starter','growth','enterprise','legacy') then
    raise exception 'Invalid plan. Choose Starter, Growth, Enterprise or existing Legacy.' using errcode = '22023';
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
  set plan_key=v_plan,status=v_status,max_users=p_max_users,current_period_end=p_period_end,
      current_period_start=case when v_status='active' and current_period_start is null then now() else current_period_start end,
      trial_ends_at=case when v_status='trial' then coalesce(p_period_end,trial_ends_at) else trial_ends_at end,
      updated_at=now()
  where tenant_id=p_tenant_id;
  if not found then raise exception 'Subscription record not found for this workspace.' using errcode = 'P0002'; end if;
  insert into public.ps_tenant_audit_log(tenant_id,actor_id,action,target_type,target_id,metadata)
  values(p_tenant_id,auth.uid(),'platform.subscription.updated','subscription',p_tenant_id::text,
    jsonb_build_object('plan_key',v_plan,'status',v_status,'max_users',p_max_users,'period_end',p_period_end));
  return true;
end;
$$;
revoke all on function public.ps_platform_update_subscription(uuid,text,text,integer,timestamptz) from public, anon;
grant execute on function public.ps_platform_update_subscription(uuid,text,text,integer,timestamptz) to authenticated;

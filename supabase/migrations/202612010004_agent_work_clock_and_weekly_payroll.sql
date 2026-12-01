-- Agent work clock, full-time/part-time compensation and weekly payslips.
-- Applied to the connected PaySaathi Supabase project on 2026-12-01.

alter table public.ps_staff_compensation
  add column if not exists work_type text not null default 'full_time',
  add column if not exists hourly_rate numeric(12,2) not null default 0,
  add column if not exists weekly_hours_target numeric(5,2) not null default 20,
  add column if not exists daily_target_hours numeric(5,2) not null default 9;
alter table public.ps_staff_compensation drop constraint if exists ps_staff_compensation_work_type_check;
alter table public.ps_staff_compensation add constraint ps_staff_compensation_work_type_check check (work_type in ('full_time','part_time'));
alter table public.ps_staff_compensation drop constraint if exists ps_staff_compensation_hourly_rate_check;
alter table public.ps_staff_compensation add constraint ps_staff_compensation_hourly_rate_check check (hourly_rate >= 0);
alter table public.ps_staff_compensation drop constraint if exists ps_staff_compensation_weekly_hours_target_check;
alter table public.ps_staff_compensation add constraint ps_staff_compensation_weekly_hours_target_check check (weekly_hours_target between 1 and 40);
alter table public.ps_staff_compensation drop constraint if exists ps_staff_compensation_daily_target_hours_check;
alter table public.ps_staff_compensation add constraint ps_staff_compensation_daily_target_hours_check check (daily_target_hours between 1 and 12);

create table if not exists public.ps_staff_work_sessions (
 id uuid primary key default gen_random_uuid(),
 staff_user_id uuid not null references auth.users(id) on delete cascade,
 started_at timestamptz not null default now(),
 last_seen_at timestamptz not null default now(),
 ended_at timestamptz,
 active_seconds bigint not null default 0 check(active_seconds>=0),
 tenant_id uuid not null references public.ps_tenants(id) on delete restrict
);
create index if not exists ps_staff_work_sessions_user_started_idx on public.ps_staff_work_sessions(staff_user_id,started_at desc);
create unique index if not exists ps_staff_work_sessions_one_open_per_staff on public.ps_staff_work_sessions(staff_user_id) where ended_at is null;
alter table public.ps_staff_work_sessions enable row level security;
revoke all on public.ps_staff_work_sessions from anon,authenticated;
grant select on public.ps_staff_work_sessions to authenticated;
drop policy if exists ps_staff_work_sessions_tenant_guard on public.ps_staff_work_sessions;
drop policy if exists ps_staff_work_sessions_read_own_or_payroll_owner on public.ps_staff_work_sessions;
create policy ps_staff_work_sessions_read_own_or_payroll_owner on public.ps_staff_work_sessions for select to authenticated
using ((staff_user_id=auth.uid() or (coalesce(public.is_paysaathi_admin(),false) and public.ps_is_payroll_owner())) and tenant_id=public.ps_current_tenant_id());

create table if not exists public.ps_staff_weekly_payroll (
 id uuid primary key default gen_random_uuid(),
 staff_user_id uuid not null references public.ps_staff_directory(user_id) on delete cascade,
 week_start date not null, week_end date not null,
 active_hours numeric(10,2) not null default 0,
 hourly_rate numeric(12,2) not null default 0,
 gross_amount numeric(12,2) not null default 0,
 bonus numeric(12,2) not null default 0,
 deductions numeric(12,2) not null default 0,
 net_amount numeric(12,2) not null default 0,
 payment_status text not null default 'pending' check(payment_status in ('pending','paid','cancelled')),
 payment_reference text, paid_at timestamptz, paid_by uuid references auth.users(id),
 created_at timestamptz not null default now(),
 tenant_id uuid not null references public.ps_tenants(id) on delete restrict,
 unique(staff_user_id,week_start),
 check(week_end>=week_start),
 check(active_hours>=0 and hourly_rate>=0 and gross_amount>=0 and bonus>=0 and deductions>=0 and net_amount>=0)
);
alter table public.ps_staff_weekly_payroll enable row level security;
revoke all on public.ps_staff_weekly_payroll from anon,authenticated;
grant select,insert,update on public.ps_staff_weekly_payroll to authenticated;
drop policy if exists ps_staff_weekly_payroll_owner_manage on public.ps_staff_weekly_payroll;
create policy ps_staff_weekly_payroll_owner_manage on public.ps_staff_weekly_payroll for all to authenticated
using (coalesce(public.is_paysaathi_admin(),false) and public.ps_is_payroll_owner() and tenant_id=public.ps_current_tenant_id())
with check (coalesce(public.is_paysaathi_admin(),false) and public.ps_is_payroll_owner() and tenant_id=public.ps_current_tenant_id());
drop policy if exists ps_staff_weekly_payroll_staff_read_own on public.ps_staff_weekly_payroll;
create policy ps_staff_weekly_payroll_staff_read_own on public.ps_staff_weekly_payroll for select to authenticated
using (staff_user_id=auth.uid() and tenant_id=public.ps_current_tenant_id());

create or replace function public.paysaathi_staff_work_start()
returns uuid language plpgsql security definer set search_path=public,auth,pg_temp as $$
declare v_id uuid; v_tenant uuid;
begin
 if auth.uid() is null or not coalesce(public.is_paysaathi_support(),false) then raise exception 'Active support-agent account required'; end if;
 select coalesce(tenant_id,public.ps_current_tenant_id()) into v_tenant from public.ps_staff_directory where user_id=auth.uid() and status='active';
 if v_tenant is null then raise exception 'Active staff profile or tenant not found'; end if;
 if not exists(select 1 from public.ps_staff_compensation where staff_user_id=auth.uid()) then raise exception 'Your work schedule has not been configured by Admin yet'; end if;
 insert into public.ps_staff_work_sessions(staff_user_id,tenant_id) values(auth.uid(),v_tenant) returning id into v_id;
 return v_id;
end $$;

create or replace function public.paysaathi_staff_work_heartbeat(p_is_active boolean default true)
returns void language plpgsql security definer set search_path=public,auth,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 update public.ps_staff_work_sessions
 set active_seconds=active_seconds+case when coalesce(p_is_active,false) then least(60,greatest(0,extract(epoch from(now()-last_seen_at))::bigint)) else 0 end,
 last_seen_at=now() where staff_user_id=auth.uid() and ended_at is null;
end $$;

create or replace function public.paysaathi_staff_work_end()
returns void language plpgsql security definer set search_path=public,auth,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 update public.ps_staff_work_sessions set
 active_seconds=active_seconds+least(60,greatest(0,extract(epoch from(now()-last_seen_at))::bigint)),
 last_seen_at=now(),ended_at=now() where staff_user_id=auth.uid() and ended_at is null;
end $$;

create or replace function public.paysaathi_staff_set_weekly_target(p_hours numeric)
returns void language plpgsql security definer set search_path=public,auth,pg_temp as $$
begin
 if auth.uid() is null or not coalesce(public.is_paysaathi_support(),false) then raise exception 'Active support-agent account required'; end if;
 if p_hours<1 or p_hours>40 then raise exception 'Choose between 1 and 40 hours per week'; end if;
 update public.ps_staff_compensation set weekly_hours_target=p_hours,updated_at=now()
 where staff_user_id=auth.uid() and work_type='part_time';
 if not found then raise exception 'Only part-time agents can change their weekly target'; end if;
end $$;

create or replace function public.paysaathi_my_work_summary()
returns jsonb language plpgsql stable security definer set search_path=public,auth,pg_temp as $$
declare c record; v_week_start date; v_month_start date; v_today date;
 v_week_seconds bigint; v_month_seconds bigint; v_today_seconds bigint; v_month_payable numeric; v_open jsonb;
begin
 if auth.uid() is null or not coalesce(public.is_paysaathi_support(),false) then raise exception 'Active support-agent account required'; end if;
 select work_type,monthly_salary,hourly_rate,weekly_hours_target,daily_target_hours into c from public.ps_staff_compensation where staff_user_id=auth.uid();
 if not found then return jsonb_build_object('configured',false); end if;
 v_week_start=date_trunc('week',now())::date; v_month_start=date_trunc('month',now())::date; v_today=now()::date;
 select coalesce(sum(active_seconds),0) into v_week_seconds from public.ps_staff_work_sessions where staff_user_id=auth.uid() and started_at>=v_week_start;
 select coalesce(sum(active_seconds),0) into v_month_seconds from public.ps_staff_work_sessions where staff_user_id=auth.uid() and started_at>=v_month_start;
 select coalesce(sum(active_seconds),0) into v_today_seconds from public.ps_staff_work_sessions where staff_user_id=auth.uid() and started_at>=v_today;
 select coalesce(sum(least(day_hours/greatest(c.daily_target_hours,1),1)),0) into v_month_payable
 from (select started_at::date,sum(active_seconds)::numeric/3600.0 day_hours from public.ps_staff_work_sessions where staff_user_id=auth.uid() and started_at>=v_month_start group by started_at::date) d;
 select jsonb_build_object('id',id,'started_at',started_at) into v_open from public.ps_staff_work_sessions where staff_user_id=auth.uid() and ended_at is null order by started_at desc limit 1;
 return jsonb_build_object('configured',true,'work_type',c.work_type,'monthly_salary',c.monthly_salary,'hourly_rate',c.hourly_rate,
 'weekly_hours_target',c.weekly_hours_target,'daily_target_hours',c.daily_target_hours,
 'week_hours',round(v_week_seconds/3600.0,2),'month_hours',round(v_month_seconds/3600.0,2),'today_hours',round(v_today_seconds/3600.0,2),
 'week_estimated',case when c.work_type='part_time' then round(v_week_seconds/3600.0*c.hourly_rate,2) else 0 end,
 'month_estimated',case when c.work_type='full_time' then round(c.monthly_salary/26.0*least(v_month_payable,26),2) else 0 end,
 'open_shift',v_open);
end $$;

create or replace function public.ps_staff_payroll_preview(p_user_id uuid,p_month date)
returns jsonb language plpgsql stable security definer set search_path=public,auth,pg_temp as $$
declare m_start date; m_end date; v_rate numeric; v_target numeric; v_days integer; v_payable numeric; v_hours numeric; v_gross numeric; v_type text;
begin
 if not (coalesce(public.is_paysaathi_admin(),false) and public.ps_is_payroll_owner()) then raise exception 'Owner payroll access required'; end if;
 m_start=date_trunc('month',p_month)::date; m_end=(m_start+interval '1 month')::date;
 select monthly_salary,daily_target_hours,work_type into v_rate,v_target,v_type from public.ps_staff_compensation where staff_user_id=p_user_id;
 if not found or v_rate is null then raise exception 'Set monthly salary rate first'; end if;
 if v_type<>'full_time' then raise exception 'Monthly payroll preview is only for full-time staff'; end if;
 with daily as (select started_at::date work_day,sum(active_seconds)::numeric/3600.0 hrs from public.ps_staff_work_sessions where staff_user_id=p_user_id and started_at>=m_start and started_at<m_end group by started_at::date)
 select count(*),coalesce(sum(least(hrs/greatest(v_target,1),1)),0),coalesce(sum(hrs),0) into v_days,v_payable,v_hours from daily;
 v_gross=round((v_rate/26.0)*least(v_payable,26),2);
 return jsonb_build_object('staff_user_id',p_user_id,'pay_month',m_start,'monthly_salary',v_rate,'daily_target_hours',v_target,
 'login_days',v_days,'payable_days',round(v_payable,2),'active_hours',round(v_hours,2),'gross_amount',v_gross,
 'calculation','Monthly salary / 26 x payable days; 9 tracked active hours = 1 payable day (Admin may set daily target)');
end $$;

create or replace function public.paysaathi_staff_weekly_payroll_preview(p_user_id uuid,p_week_start date)
returns jsonb language plpgsql stable security definer set search_path=public,auth,pg_temp as $$
declare v_hours numeric; v_rate numeric; v_type text; v_week date; v_end date; v_tenant uuid;
begin
 if not (coalesce(public.is_paysaathi_admin(),false) and public.ps_is_payroll_owner()) then raise exception 'Payroll owner permission required'; end if;
 v_week=date_trunc('week',p_week_start::timestamp)::date; v_end=v_week+6;
 select work_type,hourly_rate,tenant_id into v_type,v_rate,v_tenant from public.ps_staff_compensation where staff_user_id=p_user_id;
 if not found or v_type<>'part_time' then raise exception 'Weekly payroll is only for configured part-time staff'; end if;
 select round(coalesce(sum(active_seconds),0)/3600.0,2) into v_hours from public.ps_staff_work_sessions
 where staff_user_id=p_user_id and started_at>=v_week and started_at<v_week+7;
 return jsonb_build_object('staff_user_id',p_user_id,'week_start',v_week,'week_end',v_end,'active_hours',v_hours,'hourly_rate',v_rate,'gross_amount',round(v_hours*v_rate,2),'tenant_id',v_tenant);
end $$;

create or replace function public.paysaathi_staff_weekly_payroll_preview(p_user_id uuid,p_week_start date)
returns jsonb language plpgsql stable security definer set search_path=public,auth,pg_temp as $$
declare v_hours numeric; v_rate numeric; v_type text; v_week date; v_end date; v_tenant uuid;
begin
 if not (coalesce(public.is_paysaathi_admin(),false) and public.ps_is_payroll_owner()) then raise exception 'Payroll owner permission required'; end if;
 v_week=date_trunc('week',p_week_start::timestamp)::date; v_end=v_week+6;
 select work_type,hourly_rate,tenant_id into v_type,v_rate,v_tenant from public.ps_staff_compensation where staff_user_id=p_user_id;
 if not found or v_type<>'part_time' then raise exception 'Weekly payroll is only for configured part-time staff'; end if;
 select round(coalesce(sum(active_seconds),0)/3600.0,2) into v_hours from public.ps_staff_work_sessions where staff_user_id=p_user_id and started_at>=v_week and started_at<v_week+7;
 return jsonb_build_object('staff_user_id',p_user_id,'week_start',v_week,'week_end',v_end,'active_hours',v_hours,'hourly_rate',v_rate,'gross_amount',round(v_hours*v_rate,2),'tenant_id',v_tenant);
end $$;

drop policy if exists tenant_isolation_guard on public.ps_staff_payroll;
drop policy if exists ps_payroll_owner_manage on public.ps_staff_payroll;
drop policy if exists ps_staff_payroll_owner_all on public.ps_staff_payroll;
create policy ps_staff_payroll_owner_manage on public.ps_staff_payroll for all to authenticated
using (coalesce(public.is_paysaathi_admin(),false) and public.ps_is_payroll_owner() and tenant_id=public.ps_current_tenant_id())
with check (coalesce(public.is_paysaathi_admin(),false) and public.ps_is_payroll_owner() and tenant_id=public.ps_current_tenant_id());
drop policy if exists ps_staff_payroll_staff_read_own on public.ps_staff_payroll;
create policy ps_staff_payroll_staff_read_own on public.ps_staff_payroll for select to authenticated
using (staff_user_id=auth.uid() and tenant_id=public.ps_current_tenant_id());

drop policy if exists tenant_isolation_guard on public.ps_staff_compensation;
drop policy if exists ps_staff_compensation_owner_all on public.ps_staff_compensation;
create policy ps_staff_compensation_owner_all on public.ps_staff_compensation for all to authenticated
using (coalesce(public.is_paysaathi_admin(),false) and public.ps_is_payroll_owner() and tenant_id=public.ps_current_tenant_id())
with check (coalesce(public.is_paysaathi_admin(),false) and public.ps_is_payroll_owner() and tenant_id=public.ps_current_tenant_id());

revoke all on function public.paysaathi_staff_work_start() from public,anon;
revoke all on function public.paysaathi_staff_work_heartbeat(boolean) from public,anon;
revoke all on function public.paysaathi_staff_work_end() from public,anon;
revoke all on function public.paysaathi_staff_set_weekly_target(numeric) from public,anon;
revoke all on function public.paysaathi_my_work_summary() from public,anon;
revoke all on function public.ps_staff_payroll_preview(uuid,date) from public,anon;
revoke all on function public.paysaathi_staff_weekly_payroll_preview(uuid,date) from public,anon;
grant execute on function public.paysaathi_staff_work_start() to authenticated;
grant execute on function public.paysaathi_staff_work_heartbeat(boolean) to authenticated;
grant execute on function public.paysaathi_staff_work_end() to authenticated;
grant execute on function public.paysaathi_staff_set_weekly_target(numeric) to authenticated;
grant execute on function public.paysaathi_my_work_summary() to authenticated;
grant execute on function public.ps_staff_payroll_preview(uuid,date) to authenticated;
grant execute on function public.paysaathi_staff_weekly_payroll_preview(uuid,date) to authenticated;

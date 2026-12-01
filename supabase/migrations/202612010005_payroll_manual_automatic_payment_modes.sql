-- Multi-tenant payroll payment modes: manual now, provider-backed automatic when onboarded.
create table if not exists public.ps_payroll_payment_settings (
 tenant_id uuid primary key references public.ps_tenants(id) on delete cascade,
 payment_mode text not null default 'manual' check(payment_mode in ('manual','automatic','hybrid')),
 payout_provider text check(payout_provider in ('cashfree','razorpayx')),
 provider_account_ref text,
 provider_connection_status text not null default 'not_connected' check(provider_connection_status in ('not_connected','pending','connected','restricted')),
 auto_pay_enabled boolean not null default false,
 part_time_cycle text not null default 'weekly' check(part_time_cycle='weekly'),
 full_time_cycle text not null default 'monthly' check(full_time_cycle='monthly'),
 require_owner_approval boolean not null default true,
 daily_payout_limit numeric(14,2) not null default 0 check(daily_payout_limit>=0),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check (not auto_pay_enabled or (payment_mode in ('automatic','hybrid') and payout_provider is not null and provider_connection_status='connected'))
);
alter table public.ps_payroll_payment_settings enable row level security;
revoke all on public.ps_payroll_payment_settings from anon,authenticated;
grant select,insert,update on public.ps_payroll_payment_settings to authenticated;
drop policy if exists ps_payroll_payment_settings_owner on public.ps_payroll_payment_settings;
create policy ps_payroll_payment_settings_owner on public.ps_payroll_payment_settings for all to authenticated
using (coalesce(public.is_paysaathi_admin(),false) and public.ps_is_payroll_owner() and tenant_id=public.ps_current_tenant_id())
with check (coalesce(public.is_paysaathi_admin(),false) and public.ps_is_payroll_owner() and tenant_id=public.ps_current_tenant_id());

create table if not exists public.ps_staff_payout_profiles (
 staff_user_id uuid primary key references public.ps_staff_directory(user_id) on delete cascade,
 tenant_id uuid not null references public.ps_tenants(id) on delete restrict,
 payout_method text not null default 'bank' check(payout_method in ('bank','upi')),
 beneficiary_name text,
 bank_name text,
 account_last4 text,
 ifsc_masked text,
 upi_id_masked text,
 provider_beneficiary_ref text,
 verification_status text not null default 'not_added' check(verification_status in ('not_added','pending','verified','rejected')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
alter table public.ps_staff_payout_profiles enable row level security;
revoke all on public.ps_staff_payout_profiles from anon,authenticated;
grant select,insert,update on public.ps_staff_payout_profiles to authenticated;
drop policy if exists ps_staff_payout_profiles_owner on public.ps_staff_payout_profiles;
create policy ps_staff_payout_profiles_owner on public.ps_staff_payout_profiles for all to authenticated
using (coalesce(public.is_paysaathi_admin(),false) and public.ps_is_payroll_owner() and tenant_id=public.ps_current_tenant_id())
with check (coalesce(public.is_paysaathi_admin(),false) and public.ps_is_payroll_owner() and tenant_id=public.ps_current_tenant_id());

alter table public.ps_staff_payroll add column if not exists payment_method text not null default 'manual';
alter table public.ps_staff_payroll add column if not exists payout_transfer_id text;
alter table public.ps_staff_payroll add column if not exists payout_status text not null default 'not_requested';
alter table public.ps_staff_payroll add column if not exists payout_provider text;
alter table public.ps_staff_weekly_payroll add column if not exists payment_method text not null default 'manual';
alter table public.ps_staff_weekly_payroll add column if not exists payout_transfer_id text;
alter table public.ps_staff_weekly_payroll add column if not exists payout_status text not null default 'not_requested';
alter table public.ps_staff_weekly_payroll add column if not exists payout_provider text;
create index if not exists ps_staff_payroll_payout_status_idx on public.ps_staff_payroll(tenant_id,payout_status);
create index if not exists ps_staff_weekly_payroll_payout_status_idx on public.ps_staff_weekly_payroll(tenant_id,payout_status);

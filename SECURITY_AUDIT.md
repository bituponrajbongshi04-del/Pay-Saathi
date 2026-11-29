# PaySaathi security review

Review date: 2026-11-29  
Project: hosted Supabase project used by PaySaathi

This document records a read-only review of the live database advisor output and selected function/table definitions. It is not a penetration test or a certification.

## Findings and decisions

### 1. RLS-enabled tables with no policies

The Supabase security advisor reported seven tables with RLS enabled and no policies:

- `paysaathi_branding_config`
- `paysaathi_gateway_config`
- `paysaathi_password_otp_challenges`
- `paysaathi_service_catalog`
- `paysaathi_site_settings`
- `paysaathi_test_payment_orders`
- `ps_login_otp_challenges`

A direct privilege check found no direct SELECT or write grants to `anon` or `authenticated` on these seven tables. With RLS enabled and no policies, direct table access is denied. This is currently fail-closed and is not a reason to add broad policies. Public pages use narrowly scoped RPCs for public catalogue/branding/status data.

### 2. Public SECURITY DEFINER RPC allowlist

The advisor reported five public RPCs executable by `anon`:

- `paysaathi_get_public_branding()` returns the public branding configuration used by the site.
- `paysaathi_get_public_services()` returns enabled service catalogue display fields.
- `paysaathi_get_public_site_status()` returns public maintenance, announcement, banner and support display fields.
- `paysaathi_get_public_support_agents()` returns active support-agent display names/IDs; presence and availability fields are explicitly returned as NULL.
- `ps_tenant_get_public_branding(text)` returns a limited branding object only for an active tenant with a verified hostname and eligible subscription.

The public branding JSON key review found presentation/support fields only (logo, theme, copy, payment display toggles and contact display fields); no provider secret/token key was present. These RPCs are intentionally public-facing and should remain narrowly scoped. Do not grant public table access as a workaround.

### 3. Authenticated SECURITY DEFINER RPCs

The advisor reported 75 SECURITY DEFINER functions executable by authenticated users. This warning alone does not prove an authorization bypass. A static screen of function bodies found identity/role/tenant checks in the authenticated RPC set, including platform-admin checks via `is_paysaathi_admin()`, agent checks, and tenant membership checks. The helper `is_paysaathi_admin()` checks the caller's `auth.uid()` against the protected `admin_users` table; that table has RLS and an authenticated own-membership read policy, with no anon SELECT grant.

This was a static review, not exhaustive adversarial testing of every RPC argument/path. Continue reviewing privileged wallet, refund, KYC, staff/payroll and tenant-management RPCs before enabling live money movement.

### 4. Performance advisor

The performance advisor reported 27 foreign keys without covering indexes. These are performance recommendations, not direct security vulnerabilities. No indexes were added during this review because the correct migration workflow and table workload/size should be checked first; adding indexes to production tables can consume resources and affect writes. Prioritize high-traffic ticket, transaction, notification and tenant lookup paths, then add indexes through reviewed migrations.

## Guardrails retained

- No service-role or secret key was added to frontend code.
- No blanket RLS policies or public table grants were added.
- No SECURITY DEFINER functions were blindly revoked or converted to SECURITY INVOKER; several are used as intentional, narrowly scoped RPCs.
- Existing customer, admin and business workflows were not modified as part of this read-only database review.

## Next verification work

1. Add adversarial tests for each admin/tenant RPC using anon, ordinary customer, support agent, tenant staff and platform-admin identities.
2. Review the complete body of high-impact wallet/refund/KYC RPCs and verify every mutation has role and ownership checks.
3. Add covering indexes for frequently queried foreign keys through a reviewed database migration.
4. Re-run Supabase security and performance advisors after each approved database change.
5. Keep real recharge, payouts and wallet funding disabled until provider credentials, signed webhooks, reconciliation and end-to-end tests are complete.


## 2026-11-29 follow-up: deployment and index triage

- GitHub Actions code validation passed for commit `603ea8fc78bc7ac1428418a16162e184f293ad19`.
- GitHub Pages deployment completed successfully for the same commit.
- Re-fetched the live repository files: `service-worker.js` is at cache version `1.3.9`; login and dashboard contain the safe "coming soon" mobile-OTP state; the original homepage title and existing homepage file remain present.
- Re-ran Supabase advisors. The same seven no-policy RLS tables, five public SECURITY DEFINER RPCs, 75 authenticated SECURITY DEFINER RPCs and 27 unindexed-FK notices remain. No database schema or grants were changed in this follow-up.
- Checked FK index coverage and relation sizes. Most flagged relations are currently only 8 KB; the largest relevant examples are also small (32 KB staff sessions, 24 KB agent activity, 16 KB tickets). Several important user/tenant foreign keys already have matching indexes. Adding 27 indexes now would create write/storage overhead without a demonstrated workload benefit. Defer index creation until real query plans and table growth justify it.
- The advisor's seven RLS/no-policy notices remain fail-closed: direct anon/authenticated grants were absent on the inspected sensitive tables. Do not add permissive policies just to silence the informational lint.
- Remaining high-priority work is dynamic authorization testing of the 75 privileged RPCs with separate anon/customer/agent/admin identities; static inspection is not a substitute for those tests.

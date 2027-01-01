# Veqrivo Multi-Service Migration Checklist

This checklist is intentionally preview-first. Do not cut over production traffic until all relevant checks pass.

## Stage 0 — Baseline
- [x] Confirm GitHub repository and default branch.
- [x] Confirm Supabase project status, region and database major version.
- [x] Inventory active Edge Functions and public tables.
- [x] Run Supabase project issue checks.
- [x] Record existing security warnings for review.
- [x] Create a dedicated architecture branch.
- [ ] Review and merge architecture documents after owner review.

## Stage 1 — Service foundation
- [x] Add preview gateway route allowlist for Support and Notifications.
- [x] Add strict HTTPS upstream validation and same-origin path resolution.
- [x] Require a 32+ character gateway secret and explicit CORS origin allowlist.
- [x] Add method allowlist, request correlation ID, bounded upstream timeout and no-store responses.
- [x] Add gateway liveness/readiness endpoints.
- [x] Add Deno security/forwarding tests and wire them into CI; latest pull-request run completed successfully.
- [x] Record the current customer, agent, admin and tenant support frontend dependencies.
- [x] Inventory all 11 active Edge Functions and document service boundaries in `COMPLETE_SERVICE_INVENTORY.md`.
- [x] Add a preview deployment runbook and secure GitHub Actions configuration requirements.
- [ ] Complete the remaining frontend call-site map for dashboard, admin, business workspace and all other service domains.
- [ ] Define OpenAPI contracts and shared error format.
- [ ] Define service-to-service authentication and secret rotation.
- [ ] Add request IDs and structured, redacted logs.
- [x] Add a preview-only Cloudflare gateway deployment workflow (deployment is safely gated on missing secrets/variables).
- [ ] Create preview-only Support and Notification upstream Workers and configure their secrets.
- [ ] Add per-service health and readiness checks.
- [x] Add and pass gateway security/forwarding tests and preview config-renderer tests.
- [ ] Add service contract tests and end-to-end tenant/role regression tests.

## Stage 2 — Support and notifications
- [ ] Map ticket create/reply/triage/assignment paths.
- [ ] Add contract tests for current behavior.
- [x] Port the existing owner-checked ticket triage function into a separate Support preview Worker with gateway-secret validation and health endpoints.
- [ ] Complete customer/agent/admin/tenant Support API adapters without moving ticket tables.
- [ ] Extract notification worker with durable idempotency, atomic claims, retries and dead-letter handling.
- [ ] Test notification provider outage and retry/dead-letter behavior.
- [ ] Test customer and agent flows end to end.
- [ ] Canary route in preview; verify rollback.

## Stage 3 — Files and KYC
- [ ] Inventory all storage buckets and policies.
- [ ] Separate public poster assets from private KYC documents.
- [ ] Verify object ownership and admin authorization.
- [ ] Test signed URL expiry and denied cross-user access.
- [ ] Test backup and restore of required object metadata.

## Stage 4 — Business workspace
- [ ] Map tenant-scoped RPCs, triggers, RLS policies and frontend calls.
- [ ] Add cross-tenant read/write regression tests.
- [ ] Extract workspace API behind an adapter.
- [ ] Test owner, admin, staff and customer roles.
- [ ] Verify old and new paths return consistent results.

## Stage 5 — Payments
- [ ] Map payment order, callback, wallet and transaction flows.
- [ ] Verify provider signature and webhook replay protections.
- [ ] Add idempotency and reconciliation tests.
- [ ] Run sandbox-only end-to-end tests.
- [ ] Confirm ledger consistency and audit trail.
- [ ] Require explicit production readiness review.

## Stage 6 — Data resilience
- [ ] Choose per-domain schema/database boundaries based on measured need.
- [ ] Document RPO and RTO targets.
- [ ] Configure independent backup destination.
- [ ] Run and record restore drill.
- [ ] Evaluate database HA/failover cost and operational burden.
- [ ] Run load and failure-injection tests.

## Do not do
- Do not delete or rename existing tables during initial extraction.
- Do not expose service-role keys in frontend or Git.
- Do not move real payment or KYC data to preview.
- Do not turn on production routing before rollback is proven.
- Do not claim full independence while the shared Supabase database remains a dependency.

## Current implementation checkpoint (2027-01-01)

The gateway source, isolated Support preview Worker and their test suites are committed on `architecture/veqrivo-service-separation`. GitHub Actions run #28 for the pull request completed successfully, including Deno type-checking and gateway security/forwarding tests. The owner has connected the GitHub repository to a Cloudflare Workers & Pages project named `pay-saathi`; a dashboard screenshot shows successful builds/deployments for that project. This does not prove that the separate `veqrivo-api-gateway-preview` Worker has been deployed or that its upstream services/secrets are configured. No production route, DNS, frontend call, Supabase schema, or live function has been changed.

Production cutover remains blocked until preview services exist, end-to-end parity tests pass, CI is green on the latest commit, and rollback is demonstrated.


## Latest CI/deployment attempt (2027-01-01)

- Gateway validation workflow run #37 passed: Deno type-check, gateway security/forwarding tests, and 5/5 preview config-renderer tests.
- Preview deployment workflow run #1 stopped at prerequisite validation before invoking Wrangler. GitHub Actions logs show the required repository variables and secrets are empty/unconfigured. No Worker was deployed.
- Required variables: `VEQRIVO_SUPPORT_SERVICE_URL`, `VEQRIVO_NOTIFICATION_SERVICE_URL`, `VEQRIVO_ALLOWED_ORIGINS`.
- Required secrets: `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `GATEWAY_SHARED_SECRET`.
- The two upstream preview Workers must be implemented and deployed before their URLs can be configured. Production remains unchanged.


## Support preview implementation checkpoint (2027-01-01)

- Added `services/support`, porting the current `paysaathi-ticket-triage` behavior into a separate Cloudflare Worker entrypoint. The service requires a matching 32+ character gateway secret before accepting the triage route and continues to validate the caller with Supabase Auth and ticket ownership checks.
- Added liveness/readiness endpoints and tests for health, missing server configuration, invalid gateway secret and unknown paths.
- Latest combined validation run #57 passed: gateway type-check, all 10 gateway tests, all 5 deployment-config tests, Support Worker type-check and all 4 Support Worker tests. PR validation run #58 and the main PaySaathi code validation run #751 also passed.
- Added a Support-only preview deployment workflow. It will stop before Wrangler if Cloudflare and Supabase secrets are not configured. No production function has been replaced and no production traffic is routed to the new Worker.
- This is only the triage slice of Support. Customer ticket CRUD, replies, agent desk, admin tools and tenant workspace adapter remain to be extracted and parity-tested.


## Latest verified checkpoint (2027-01-01)

- GitHub Actions run #57: success for gateway + Support preview source, including 10 gateway tests, 5 deployment-config tests and 4 Support tests.
- GitHub Actions PR run #58: success. Main repository validation run #751: success.
- The first Support deployment attempt stopped at the Support source test step because Deno dependencies were not installed in that workflow. The workflow has since been corrected to install dependencies before checks; no subsequent deployment attempt is confirmed yet.
- The gateway deployment attempt stopped before Wrangler because the required GitHub Actions variables and secrets were empty. No Cloudflare Worker was deployed.

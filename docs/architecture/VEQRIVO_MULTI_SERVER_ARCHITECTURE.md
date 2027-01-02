# Veqrivo Multi-Service Architecture

Status: architecture baseline and staged migration plan (not a production deployment).

## Goals
- Split major workloads into independently deployable services with clear ownership.
- Keep the existing customer website, login, admin console, data and payment flows working during migration.
- Reduce blast radius: a support or notification failure must not take down unrelated website routes.
- Add observability, retries, idempotency and tested recovery before moving critical traffic.
- Keep the initial design compatible with a low/zero-cost pilot; add paid infrastructure only after measured need.

## Verified current baseline (2027-01-01)
- Repository: `bituponrajbongshi04-del/Pay-Saathi`, default branch `main`; static HTML/CSS/JavaScript and PWA/Android assets.
- Current frontend is GitHub Pages.
- Supabase project `hhqcycwfvxoxjizlbivv` is ACTIVE_HEALTHY, region `ap-southeast-2`, PostgreSQL 17.
- The project currently hosts the database, Auth, Storage and 11 active Edge Functions.
- Existing active functions include payment-order creation, email, ticket notifications, ticket triage, tenant-domain verification, password OTP and other application endpoints.
- The public schema contains numerous operational tables, including profiles, wallet, transactions, KYC, staff, tenant/workspace and support data.
- Supabase security/performance/health checks completed; the critical-severity query returned no findings. The warning-level audit did report multiple permissive RLS policies and other warnings which must be reviewed before moving data or relaxing access controls.
- No production service was moved, no schema was changed, and no secrets were added as part of this architecture baseline.

## Target logical services

| Service | Owns | First deployment boundary |
|---|---|---|
| Web edge | Static site, PWA assets, cache headers | GitHub Pages initially; evaluate Cloudflare Pages in a separate preview |
| API gateway | Routing, request IDs, rate limits, service auth | Thin edge worker; no business data ownership |
| Identity | Authentication integration, session validation, role claims | Keep Supabase Auth as system of record |
| Business workspace | Tenant/workspace, membership, staff and business settings | Separate API package; existing DB remains source of truth initially |
| Payments | Payment order lifecycle, provider callbacks, reconciliation | Isolated server-side function/service; no browser trust |
| KYC | Document intake, access checks, review workflow | Isolated service and private storage paths |
| Support | Ticket triage, assignment, messages, agent workflow | Existing ticket functions grouped behind a support API |
| Notifications | Email and event delivery | Independent queue/worker with retry and deduplication |
| File service | Upload authorization, metadata, signed access | Supabase Storage initially; private KYC and public assets separated |
| Analytics | Aggregated product events and health metrics | Read-only pipeline; no direct writes to financial tables |
| Backup/recovery | Scheduled exports, snapshots, restore drills | Independent destination/account where practical |

A logical service is not necessarily a dedicated physical VM. Use separately deployed serverless/edge services with independent configuration and scaling. Do not create ten always-on servers before traffic justifies the cost.

## Deployment recommendation
1. Keep GitHub Pages as the production frontend during the pilot.
2. Use Cloudflare Workers as optional independently deployed API/service runtimes, starting with non-critical services. Do not make Cloudflare a required dependency until preview tests pass.
3. Keep Supabase Auth and the existing Postgres database as the initial system of record. This is a deliberate transitional shared dependency, not full database isolation.
4. Put secrets only in the hosting provider's secret manager; never in GitHub source or browser bundles.
5. Use a gateway with strict allowlisted routes, service-to-service authentication, request IDs, rate limits and bounded timeouts.
6. Use asynchronous events for notifications and analytics. Persist an outbox/event record before delivery; consumers must be idempotent.
7. Payment and KYC endpoints remain server-side, authenticated, audited and fail-closed.

## Data ownership and isolation
- Assign one owning service per data domain. Other services call the owner API rather than writing its tables directly.
- During the first stage, existing tables remain in the current Supabase project. No table moves or schema renames until the dependency map and tests are complete.
- Later, evaluate separate schemas or databases only where isolation, compliance, scale or availability requires it. Cross-database calls must use explicit APIs/events, not hidden direct coupling.
- Never copy production user/KYC/payment data into a development environment without approved sanitization and access controls.
- Preserve current user IDs, tenant IDs, transaction IDs and audit history during any migration.
- KYC objects must remain private; use short-lived signed access and verify ownership/role server-side.
- Payment status must be derived from verified provider callbacks/reconciliation, never a client redirect.

## Reliability model
- A failed support/notification/analytics service must not block login, dashboard or payment reads.
- Use circuit breakers, bounded retries with jitter, dead-letter handling and idempotency keys.
- For payment writes, never blindly retry a non-idempotent provider operation.
- Gateway health checks should route only to healthy service instances. This alone does not provide database failover.
- The current Supabase database remains a shared failure domain until a separately funded and tested database HA/restore design is approved.
- Backups are not complete until a restore drill proves data can be recovered within documented RPO/RTO targets.

## Security controls
- Verify JWTs and authorization at every service boundary; do not trust user-editable metadata for privileges.
- Keep service-role/secret keys out of browser code and Git.
- Apply least-privilege database roles and RLS; review all SECURITY DEFINER functions and grants.
- Separate public assets from private KYC and account documents.
- Redact tokens, OTPs, payment credentials and document contents from logs.
- Add per-service audit logs and alerting for privileged operations.

## Staged rollout
### Stage 0 — Baseline (this branch)
Document current services, dependencies, deployment boundaries and risk. No production changes.

### Stage 1 — Service foundation
Create a versioned API contract, request/correlation IDs, environment separation, health endpoints, CI checks and secret inventory. Build preview deployments only.

### Stage 2 — Support and notifications
Extract support and notification endpoints behind independent service boundaries. Keep existing database tables and RPCs. Test ticket creation, triage, replies, assignment and notification failure behavior.

### Stage 3 — File and KYC boundary
Separate upload authorization and private document access. Test ownership, admin review, signed URL expiry and denied cross-user access.

### Stage 4 — Business workspace
Separate tenant/workspace APIs. Add cross-tenant read/write tests before any production routing switch.

### Stage 5 — Payments
Isolate payment order creation, callbacks and reconciliation. Require provider sandbox tests, signature verification, idempotency and ledger consistency before any production cutover.

### Stage 6 — Data isolation and resilience
Only after dependency mapping: consider per-domain schemas/databases, independent backup destination, restore drills, and database HA options.

## Rollout and rollback rules
- Deploy each service to preview first and run contract, authorization, regression and failure-injection tests.
- Use feature flags or route-level canaries for cutover.
- Keep old endpoints available until the new route has passed a defined observation window.
- Roll back routing first; do not reverse database migrations unless a tested rollback exists.
- Never perform destructive schema or data migration as part of a frontend-only release.
- Record owner, dashboard, alert destination, secrets, dependencies, RPO/RTO and rollback steps for every service before production.

## Acceptance criteria
- A service can deploy and roll back without deploying unrelated services.
- A service outage is isolated from unrelated user journeys.
- All inter-service calls authenticate and enforce authorization.
- Payment and KYC regression tests pass.
- Cross-tenant isolation tests pass.
- No secret appears in repository history or client bundles.
- Backup restore is demonstrated and documented.
- Costs and usage limits are visible before production rollout.

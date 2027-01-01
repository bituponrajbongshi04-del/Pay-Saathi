# Veqrivo target service architecture

## Goal
Run each business domain as an independently deployable Cloudflare Worker/service behind a controlled API gateway. A failure, deploy, or traffic spike in one domain must not require redeploying unrelated domains. Keep the existing GitHub Pages frontend and Supabase system of record stable during migration.

## Service map

| Domain | Service | Owns | First-stage data rule |
|---|---|---|---|
| Edge routing | API Gateway | Routing, CORS, request IDs, upstream timeout policy | No business writes |
| Identity | Identity/Auth adapter | Session verification, role and tenant claims | Supabase Auth remains source of truth |
| Discovery | Search | Service catalogue search, retailer/tool discovery, filters and ranking | Read-only indexed projection; no direct payment writes |
| Commerce | Orders | Order lifecycle and order status | Own order records through approved APIs |
| Money | Payments | Provider checkout, signed callbacks, reconciliation | No wallet credit from browser or unsigned callback |
| Money | Wallet/Ledger | Immutable ledger, balances, adjustments | Append-only ledger; idempotent transaction keys |
| Compliance | KYC | KYC submissions, review state, private document access | Private storage; least-privilege access |
| Customer operations | Support | Tickets, messages, assignments, agent workflows | Preserve current RLS/RPC and tenant contracts during adapter migration |
| Communications | Notifications | Email/SMS/in-app delivery, templates, retries | Durable outbox, unique event key, provider idempotency where supported |
| Business | Tenant/Workspace | Business profile, staff, membership, tenant settings | Enforce tenant scope on every request |
| Operations | Admin | Admin-only controls and audited privileged actions | Strong role checks; no client-trusted role |
| Integrations | Webhooks | Provider callbacks and outbound integrations | Signature verification, replay protection, deduplication |
| Insights | Analytics | Aggregates, operational metrics and reporting | Read models only; never source of truth for money |

## Shared platform rules
- Every service is a separately named Worker with its own deployment workflow, configuration, secrets, health/readiness endpoint, logs and rollback path.
- Gateway is a router, not an authorization authority. Every upstream independently verifies the Supabase JWT, active account, tenant membership, role and resource ownership.
- Never share service-role credentials with the browser. Keep provider credentials and shared service secrets in Worker secrets/GitHub Actions secrets only.
- Use explicit origin allowlists, request size limits, per-route rate limits, bounded timeouts, no-store on private responses, correlation IDs and redacted structured logs.
- Use service-to-service authentication and reject direct untrusted calls. Rotate shared secrets without logging them.
- Keep business writes inside the owning domain. Other services call its API or consume its events rather than writing its tables.
- Use an outbox/event pattern for asynchronous work; consumers must be idempotent and retry with bounded backoff and a dead-letter/reconciliation path.
- Keep payment and wallet operations isolated from general support/search traffic. Wallet changes require immutable ledger entries and unique idempotency keys.
- Search is a separate read-oriented service. Indexes are derived projections and can be rebuilt; they must not become the authoritative store for pricing, stock, balances or permissions.
- Each service must have contract tests, auth/tenant negative tests, dependency-failure tests, health checks and a documented rollback before traffic is moved.

## Migration sequence
1. Inventory current frontend call sites, Edge Functions, RPCs, tables, RLS policies and storage policies.
2. Extract Support and Notifications behind compatibility adapters while existing Edge Functions remain available as rollback targets.
3. Build Search as a read-only projection and validate freshness/rebuild behavior.
4. Build Orders, then Payments and Wallet/Ledger with provider sandbox, signature, replay, idempotency and reconciliation tests.
5. Extract KYC, Tenant/Workspace, Admin and Webhooks after authorization and data ownership contracts are documented.
6. Add canary routing per endpoint, compare old/new responses, monitor error rate and latency, and keep an immediate route rollback.
7. Only remove old functions after a measured stability window and verified backups.

## Production safety gates
- No production DNS, frontend endpoint, Supabase schema, RLS, data, or payment flow is changed by preview work.
- No PR is merged or production route switched while required secrets, service URLs, tests, tenant/auth parity or rollback evidence are missing.
- Cloudflare Worker preview deployments are not proof of production readiness. Test real preview endpoints, secrets, upstream authentication, logs and failure behavior.
- Database migrations must be additive and reversible where possible; take and verify backups before any destructive migration.
- A service is not "complete" until its actual UI call sites are wired, end-to-end tests pass, monitoring exists, and rollback is demonstrated.

## Current implementation status
- Gateway preview foundation: source and tests exist; deployment prerequisites remain to be verified.
- Support preview: triage-only slice exists; complete ticket CRUD, replies, agent desk, admin and tenant adapters are still pending.
- Notifications: existing Supabase Edge Function is the current live implementation; isolated Worker extraction is pending.
- Search, Orders, Payments, Wallet/Ledger, KYC, Tenant, Admin, Webhooks and Analytics: boundaries defined here; implementation and integration are pending.
- Production traffic remains on the existing system.

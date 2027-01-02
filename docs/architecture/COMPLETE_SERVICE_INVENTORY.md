# Veqrivo complete service inventory and extraction readiness

Audit date: 2027-01-01. Project: Supabase `hhqcycwfvxoxjizlbivv` (ACTIVE_HEALTHY, PostgreSQL 17, ap-southeast-2). Read-only inventory; no production function, table, policy, or secret was changed.

## Current Supabase Edge Functions

The project currently reports 11 ACTIVE Edge Functions. All are configured with JWT verification enabled.

| Function | Observed role / evidence | Target boundary | Readiness |
|---|---|---|---|
| `paysaathi-ticket-triage` | Verifies Supabase user, ticket ownership and customer reply; performs rule-based triage and staff escalation. | Support | Candidate, but requires full request/response and tenant-parity tests. |
| `paysaathi-ticket-notify` | Verifies caller/profile/ticket, resolves customer/agent/support recipients and sends email through Resend. | Notifications | Candidate only after durable outbox/idempotency and retry audit. |
| `paysaathi-create-agent` | Admin-only agent invitation/profile/support-staff registration. | Support identity/admin operations | Keep in Supabase until admin role and invitation flows have a tested adapter. |
| `paysaathi-publish-notice` | Admin/workspace-scoped notice publishing, image upload to Storage and tenant checks. | Business / Notifications | Requires storage ownership, tenant role and cleanup parity tests. |
| `paysaathi-verify-tenant-domain` | Validates tenant owner/admin membership and DNS TXT ownership; updates tenant domain and audit log. | Business / Domains | Keep separate from general gateway; test DNS timeout and tenant isolation. |
| `password-email-otp` | Password/email OTP flow with challenge records and Supabase Auth email delivery. | Identity | Keep on Supabase Auth boundary; security-sensitive and not part of first extraction. |
| `send-email` | Generic Resend email sender. | Notifications | Do not expose as a general unauthenticated email relay; restrict to trusted server-side callers and approved templates. |
| `paysaathi-ai` (listed under deployed slug `supabase-functions-deploy-paysaathi-ai`) | Function exists; complete code/behavior review still required. | AI / Automation | Not ready to move until prompts, provider secrets, data access and abuse controls are mapped. |
| `bright-service` | Large admin operations function; code includes admin verification, user/profile updates and protected account deletion checks. | Admin / Account operations | High-risk; keep in place until each operation has explicit authorization and audit parity. |
| `create-payment-order` | Fails closed with `PAYMENT_PROVIDER_NOT_CONFIGURED`; no checkout or wallet credit. | Payments | Keep disabled until provider, signed callback, replay protection and reconciliation are configured. |
| `super-endpoint` | Retired legacy wallet mutation endpoint; documented behavior is HTTP 410. | None | Do not migrate or restore. |

## Data and coupling observations

- The database is healthy and remains the current shared system of record. Moving code to Workers does not create independent database failover.
- Support uses `ps_tickets`, `ps_ticket_messages`, support-staff/agent records, tenant-aware RPCs and direct frontend operations across customer, agent, admin and business-workspace screens.
- Notification delivery depends on ticket/profile/branding records and Resend. Existing event-log uniqueness is not, by itself, proof that concurrent sends and provider retries are idempotent.
- Tenant notice publishing depends on private authorization decisions plus Supabase Storage. It must not be moved as a simple HTTP proxy.
- Payments, OTP, KYC, wallet, account administration and AI are higher-risk domains. They must not be combined into the first Support/Notifications extraction.

## Recommended independent runtime layout

1. **Gateway Worker** — routing, request IDs, CORS allowlist, bounded timeouts and service-to-service authentication only. It must not own business data.
2. **Support Worker** — ticket and triage API; validates Supabase JWT and customer/agent/admin/tenant authorization on every request.
3. **Notification Worker** — consumes durable, deduplicated events; owns delivery attempts, provider timeouts, retry policy and dead-letter handling.
4. **Business Worker** — later extraction for tenant/workspace/domain/notice operations after RPC, RLS and Storage parity tests.
5. **Identity** — retain Supabase Auth and current OTP function initially.
6. **Payments** — isolated later, after payment provider onboarding and signed webhook lifecycle.
7. **AI / admin / KYC / files / analytics / backup** — separate later projects with their own threat models and acceptance tests.

## Hard deployment gates

- No frontend traffic is switched until customer, agent, admin and tenant flows pass parity tests.
- Every upstream independently validates the end-user JWT; the gateway's shared secret is not user authorization.
- Notification events have durable IDs, unique dedupe keys, atomic claim/lease semantics, bounded retries and a dead-letter path.
- Cross-tenant and cross-user negative tests pass.
- Preview deployments are reachable only through preview URLs; no production custom domain or route is attached.
- Rollback is demonstrated before canary.
- No production table, RLS policy, Edge Function, DNS record or payment flow is changed as part of the initial preview deployment.

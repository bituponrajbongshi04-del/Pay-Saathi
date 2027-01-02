# Veqrivo current backend function map

Baseline inspected: `main` branch, 2027-01-01. This is a read-only inventory; production functions are not changed by this document.

| Current function | Observed responsibility | Migration destination | Safety notes |
|---|---|---|---|
| `paysaathi-ticket-triage` | Authenticates the caller with Supabase Auth, verifies ticket ownership and customer replies, classifies tickets, and escalates eligible replies to available support staff. | Support service | Preserve owner checks, tenant-scoped staff selection, and existing triage behavior. Do not duplicate the existing rule-based triage engine. |
| `paysaathi-ticket-notify` | Authenticates the caller, checks active profile and ticket state, resolves recipients, reads support branding, and sends ticket-related email through Resend. | Notification worker, invoked by Support service | Preserve event authorization and recipient rules. Add durable event/outbox + idempotency before asynchronous extraction; do not send duplicate emails on retries. |
| `create-payment-order` | Currently fails closed with `PAYMENT_PROVIDER_NOT_CONFIGURED`; it does not initiate checkout or credit a wallet. | Payments service | Keep disabled until provider credentials, signed callbacks, replay protection, reconciliation and sandbox tests exist. |
| `super-endpoint` | Retired legacy wallet mutation endpoint; returns 410 and does not change balances. | Do not migrate; keep retired | Never restore caller-supplied user/amount wallet mutation. |
| `paysaathi-create-agent` | Admin-only agent invitation and support-staff registration. | Support identity/admin operations | Keep in Supabase until admin role and invitation flows have a tested adapter. |
| `paysaathi-publish-notice` | Tenant-scoped notice publishing and image upload to Supabase Storage. | Business / Notifications | Requires storage ownership, tenant role and cleanup parity tests. |
| `paysaathi-verify-tenant-domain` | Verifies tenant owner/admin and DNS TXT ownership, then updates domain and audit log. | Business / Domains | Requires tenant-isolation and DNS timeout tests. |
| `password-email-otp` | Password/email OTP flow using Supabase Auth and challenge records. | Identity | Keep on Supabase Auth boundary initially. |
| `send-email` | Generic Resend email sender. | Notifications | Must not become an open email relay; restrict trusted callers/templates. |
| `bright-service` | Large admin operations function including account/profile operations and protected deletion checks. | Admin / Account operations | High-risk; requires per-operation authorization and audit parity. |
| `paysaathi-ai` (deployed slug `supabase-functions-deploy-paysaathi-ai`) | AI function; full prompt/provider/data-access audit remains required. | AI / Automation | Do not move until prompts, secrets and abuse controls are mapped. |

## Initial extraction order

1. **Support API**: first map the frontend calls for ticket create, list, detail, reply, assignment and triage. Keep the current Supabase tables and functions as the production system of record while a preview adapter is tested.
2. **Notification worker**: keep email delivery separate from ticket business logic. Introduce an event identifier and durable deduplication before retries or queue delivery.
3. **Payments**: do not extract into a live service until the provider lifecycle is actually configured and verified. Current payment-order endpoint is intentionally disabled.
4. **Legacy wallet endpoint**: no extraction; it remains retired.

## Known limitations / next mapping work

- This map covers four inspected Edge Functions only; it is not a complete inventory of all active functions.
- Frontend call sites, database triggers/RPCs, RLS policies and storage access still need a full dependency map before implementing adapters.
- Existing ticket and notification functions continue to run in Supabase. The preview gateway must not route production traffic to new services until parity, tenant authorization, retry/idempotency, and rollback tests pass.
- The gateway's shared Supabase database remains a common dependency. Independent service deployments alone do not create database failover.

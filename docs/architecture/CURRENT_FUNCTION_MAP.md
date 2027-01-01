# Veqrivo current backend function map

Baseline inspected: `main` branch, 2027-01-01. This is a read-only inventory; production functions are not changed by this document.

| Current function | Observed responsibility | Migration destination | Safety notes |
|---|---|---|---|
| `paysaathi-ticket-triage` | Authenticates the caller with Supabase Auth, verifies ticket ownership and customer replies, classifies tickets, and escalates eligible replies to available support staff. | Support service | Preserve owner checks, tenant-scoped staff selection, and existing triage behavior. Do not duplicate the existing rule-based triage engine. |
| `paysaathi-ticket-notify` | Authenticates the caller, checks active profile and ticket state, resolves recipients, reads support branding, and sends ticket-related email through Resend. | Notification worker, invoked by Support service | Preserve event authorization and recipient rules. Add durable event/outbox + idempotency before asynchronous extraction; do not send duplicate emails on retries. |
| `create-payment-order` | Currently fails closed with `PAYMENT_PROVIDER_NOT_CONFIGURED`; it does not initiate checkout or credit a wallet. | Payments service | Keep disabled until provider credentials, signed callbacks, replay protection, reconciliation and sandbox tests exist. |
| `super-endpoint` | Retired legacy wallet mutation endpoint; returns 410 and does not change balances. | Do not migrate; keep retired | Never restore caller-supplied user/amount wallet mutation. |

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

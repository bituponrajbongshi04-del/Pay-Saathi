# Veqrivo support frontend dependency map

Baseline inspected: `main` branch, 2027-01-01. This is a read-only dependency inventory. No production frontend or database behavior is changed by this document.

## Observed call paths

| Surface | Current data/API dependency | Migration implication |
|---|---|---|
| `contact-support.html` | Inserts customer tickets directly into `ps_tickets`; reads customer tickets and recent messages from `ps_tickets` and `ps_ticket_messages`; calls `paysaathi-ticket-triage` after ticket creation and customer reply; calls `paysaathi-ticket-notify` for ticket and reply email; calls `paysaathi_get_public_branding` and `paysaathi_my_ticket_agent_names`. | A Support API adapter must preserve ticket create/list/reply contracts and both RPC results. Email calls should become Support -> Notification events only after durable idempotency is confirmed. |
| `dashboard.html` | Contains an integrated customer Support tab; further exact call-site mapping is required from its full module script. | Do not route this surface until all ticket and message operations are enumerated and contract-tested. |
| `support.html` | Support-agent desk loads assigned tickets directly from `ps_tickets`; agent replies and activity use `ps_ticket_messages` and existing RPC/table policies. | Agent authorization and tenant-scoped assignment must remain server-enforced; no browser-supplied agent identity can be trusted. |
| `admin.html` | Admin support console reads and writes ticket/message records, staff/agent information, activity and protected customer lookup RPCs. | Admin operations need a separate privileged API boundary with explicit admin checks and audit logging. |
| `business-admin.html` | Uses `ps_tenant_staff_list_tickets`, `ps_tenant_admin_assign_ticket`, and tenant membership RPCs. | Workspace support actions must preserve tenant-scoped RPC behavior and role restrictions. |

## Migration blockers

- Support is not currently a single isolated function. The frontend has direct table access and RPC dependencies across customer, agent, admin and business-workspace surfaces.
- Moving only `paysaathi-ticket-triage` would not isolate support and would leave direct database paths in the browser.
- The existing notification function already has a database event log with a unique event key. Its retry behavior and concurrent delivery semantics need a focused audit before extracting a queue worker; do not add blind retries around Resend.
- No gateway route is enabled in production. The existing Supabase Edge Functions and database remain the production system of record.

## Safe extraction sequence

1. Enumerate all frontend operations for customer, agent, admin and tenant support surfaces.
2. Freeze current request/response contracts and add regression tests.
3. Introduce a server-side Support adapter that validates Supabase JWT, ticket ownership, tenant membership and role.
4. Move the frontend one surface at a time behind a feature-flagged compatibility adapter; keep the existing DB/RPC implementation as fallback during preview.
5. Move notifications behind an idempotent event/outbox boundary and test duplicate, retry, provider timeout and partial-recipient outcomes.
6. Canary only after customer/agent/admin/tenant parity and rollback tests pass.

## Security note

The gateway's shared secret is only service-to-service authentication. It does not replace end-user JWT validation or domain authorization. Upstream services must verify both on every request.

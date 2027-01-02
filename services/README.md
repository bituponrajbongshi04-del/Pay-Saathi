# Veqrivo services workspace

Each directory under this folder is intended to be deployed independently.

## Gateway (preview foundation)
- Source: `gateway/src/index.ts`
- Routes only the allowlisted `/api/support/*` and `/api/notifications/*` paths.
- Requires a bearer authorization header but does not itself validate Supabase JWT claims. Every upstream service MUST validate the JWT and authorize the user independently.
- Uses HTTPS upstreams, a 12-second timeout, no-store responses and a correlation ID.
- Requires a high-entropy `GATEWAY_SHARED_SECRET` (at least 32 characters); the gateway fails closed with 503 if it is missing or too short. Configure the same secret in the gateway and each upstream secret store. Upstreams must reject requests without the expected secret.
- Requires an explicit comma-separated `ALLOWED_ORIGINS` allowlist for browser origins. Unknown origins and preflights are rejected; no wildcard CORS is used.
- Allows only GET, HEAD, POST, PUT, PATCH and DELETE; TRACE and other methods are rejected.
- Rejects any resolved upstream URL whose origin differs from the configured service origin, preventing path-based origin escape/SSRF.
- If an upstream is absent or unavailable, returns a controlled 503. It never silently falls back to another service.
- This gateway is not yet wired into the production frontend and must not be deployed to production until service origins, secrets, CORS policy and end-to-end tests are configured.

## Service extraction rules
1. Extract one domain at a time. Keep current Supabase tables and RLS policies as the system of record during the first rollout.
2. Preserve existing endpoint names and payloads behind adapters until all clients are migrated.
3. Every service validates user JWT, tenant membership and role server-side.
4. Use a service-owned API for writes; other services do not write another domain's tables.
5. Notification delivery must be idempotent and retryable. Payment operations require provider signature verification and idempotency. KYC objects remain private.
6. Add health/readiness endpoints, metrics, alerting, rate limits, structured redacted logs and rollback instructions before cutover.

## Service map
See [`ARCHITECTURE.md`](./ARCHITECTURE.md) for the full domain split, ownership rules, migration sequence and production safety gates. Search is deliberately a separate read-oriented service; payment and wallet/ledger workloads are isolated from support and discovery traffic.

## Current status
Gateway foundation is source-only. Support preview currently contains the triage slice only; complete ticket, reply, agent, admin and tenant adapters remain pending. Notification extraction and preview deployment remain pending. Existing Supabase Edge Functions remain live and unchanged. No production traffic is routed through this gateway.

# Veqrivo API gateway (preview only)

Health endpoints:
- `GET /healthz` -> liveness only; does not reveal configuration.
- `GET /readyz` -> readiness; returns 503 until both HTTPS upstream URLs, the 32+ character shared secret and a non-empty origin allowlist are configured.

Routes:
- `/api/support/*` -> `SUPPORT_SERVICE_URL`
- `/api/notifications/*` -> `NOTIFICATION_SERVICE_URL`

Required upstream behavior:
- Validate Supabase access tokens with Supabase Auth (never trust the presence of a token alone).
- Validate ticket ownership, workspace membership and role for every operation.
- Always validate `x-veqrivo-gateway-secret` using constant-time comparison.
- Apply per-user and per-IP rate limits at the upstream boundary.
- Do not log Authorization headers, secrets, OTPs, KYC content or payment data.

The gateway is not a security substitute for upstream authorization. Keep this service off production until upstream services are deployed and tested.

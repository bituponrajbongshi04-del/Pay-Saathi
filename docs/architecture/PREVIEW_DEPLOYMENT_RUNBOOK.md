# Veqrivo preview deployment runbook

This runbook deploys only the separate preview gateway Worker. It must never deploy the existing `pay-saathi` Worker or the production website.

## Current state

- GitHub repository is connected to a Cloudflare Workers & Pages project named `pay-saathi` (verified from the owner's dashboard screenshot).
- The screenshot showed the project had no enabled Workers URL, no custom domain and no routes.
- The separate source Worker is named `veqrivo-api-gateway-preview`.
- Gateway code and security tests exist in `services/gateway`.
- GitHub Actions validation run #28 passed Deno type-checking and gateway security/forwarding tests.
- The separate gateway has not yet been deployed or tested against real preview upstreams.

## Required GitHub repository secrets

Add these through GitHub repository Settings -> Secrets and variables -> Actions. Never put values in source files, issue comments or chat.

- `CLOUDFLARE_API_TOKEN`: Cloudflare API token scoped to Workers deployment for this account. Creating a new Worker requires Workers product Admin permission; use the narrowest permissions Cloudflare supports.
- `CLOUDFLARE_ACCOUNT_ID`: Cloudflare account ID.
- `GATEWAY_SHARED_SECRET`: random secret with at least 32 characters. Store the same value as a secret on each upstream Worker, never as a plain variable.

## Required GitHub repository variables

Add these through Settings -> Secrets and variables -> Actions -> Variables:

- `VEQRIVO_SUPPORT_SERVICE_URL`: HTTPS base URL of the preview Support Worker, including trailing slash.
- `VEQRIVO_NOTIFICATION_SERVICE_URL`: HTTPS base URL of the preview Notification Worker, including trailing slash.
- `VEQRIVO_ALLOWED_ORIGINS`: exact preview web origin(s), comma-separated; no wildcard.

The two upstream Workers must be deployed first and must validate both the user's Supabase JWT and `x-veqrivo-gateway-secret` on every request. They must expose `GET /healthz` and `GET /readyz`.

## Safe order

1. Deploy Support and Notification Workers as preview-only services with no production routes.
2. Configure their Supabase URL, publishable/anon key and server-only service key through Cloudflare Worker secrets. Do not expose service-role credentials in browser code.
3. Configure each upstream to verify the shared gateway secret using a constant-time comparison and independently verify Supabase user identity/authorization.
4. Configure gateway URLs/origins as GitHub repository variables and the gateway secret as a GitHub repository secret.
5. Deploy `veqrivo-api-gateway-preview` using a manual workflow_dispatch from `architecture/veqrivo-service-separation`.
6. Verify /healthz, /readyz, allowed-origin preflight, missing/invalid JWT, invalid gateway secret, upstream timeout, customer ticket flow, agent flow, admin flow, tenant isolation and rollback.
7. Only after passing all tests, review a separate production migration PR. Do not add production DNS or custom domains during preview.

## Stop conditions

Stop deployment if any required variable or secret is missing, if an upstream is not ready, if a test touches production data, or if the deployment proposes changing `pay-saathi`, GitHub Pages production, Supabase production schema or production routes.

## Current blocker

The ChatGPT workspace has GitHub and Supabase access but no Cloudflare account-management/deployment tool. GitHub-to-Cloudflare repository integration is not the same as granting this workspace Cloudflare deployment credentials. The user must configure the listed encrypted GitHub secrets/variables or use Cloudflare's secure GitHub integration; credentials must never be pasted into chat.


## First automated deployment attempt

GitHub Actions run #1 executed the renderer tests successfully (5/5) and then stopped at prerequisite validation because the required repository variables and secrets were empty. Wrangler was not invoked. This is an intentional fail-closed result, not a Cloudflare deployment failure.
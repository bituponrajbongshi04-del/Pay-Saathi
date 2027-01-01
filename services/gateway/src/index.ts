export interface Env {
  SUPPORT_SERVICE_URL?: string;
  NOTIFICATION_SERVICE_URL?: string;
  GATEWAY_SHARED_SECRET?: string;
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store" },
  });

const routes = [
  { prefix: "/api/support/", target: "support" as const },
  { prefix: "/api/notifications/", target: "notifications" as const },
];

function resolveTarget(pathname: string, env: Env): string | null {
  const route = routes.find((item) => pathname.startsWith(item.prefix));
  if (!route) return null;
  const origin = route.target === "support" ? env.SUPPORT_SERVICE_URL : env.NOTIFICATION_SERVICE_URL;
  return origin || null;
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (request.method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: {
          "access-control-allow-origin": url.origin,
          "access-control-allow-methods": "GET,POST,PUT,PATCH,DELETE,OPTIONS",
          "access-control-allow-headers": "authorization, apikey, content-type, x-client-info, x-request-id",
          "access-control-max-age": "600",
          "vary": "origin",
        },
      });
    }

    const route = routes.find((item) => url.pathname.startsWith(item.prefix));
    const target = resolveTarget(url.pathname, env);
    if (!route || !target) return json({ error: "Route not found", code: "GATEWAY_ROUTE_NOT_FOUND" }, 404);
    if (!request.headers.get("authorization")) {
      return json({ error: "Authentication required", code: "AUTH_REQUIRED" }, 401);
    }
    if (!env.GATEWAY_SHARED_SECRET) {
      return json({ error: "Gateway authentication is not configured", code: "GATEWAY_AUTH_NOT_CONFIGURED" }, 503);
    }

    let targetUrl: URL;
    try {
      targetUrl = new URL(target);
      if (targetUrl.protocol !== "https:" || targetUrl.username || targetUrl.password) {
        throw new Error("A credential-free HTTPS upstream is required");
      }
    } catch {
      return json({ error: "Service is not configured", code: "SERVICE_UNAVAILABLE" }, 503);
    }

    const suffix = url.pathname.slice(route.prefix.length);
    let upstream: URL;
    try {
      // Resolve against a fixed trailing-slash base, then reject any origin escape
      // (including //host and backslash URL-normalization tricks).
      const base = new URL(targetUrl.href.endsWith("/") ? targetUrl.href : targetUrl.href + "/");
      upstream = new URL(suffix + url.search, base);
      if (upstream.origin !== targetUrl.origin || upstream.protocol !== "https:") {
        return json({ error: "Invalid upstream path", code: "INVALID_UPSTREAM_PATH" }, 400);
      }
    } catch {
      return json({ error: "Invalid upstream path", code: "INVALID_UPSTREAM_PATH" }, 400);
    }

    const headers = new Headers(request.headers);
    headers.set("x-veqrivo-request-id", request.headers.get("x-request-id") || crypto.randomUUID());
    headers.delete("host");
    headers.delete("content-length");
    headers.set("x-veqrivo-gateway-secret", env.GATEWAY_SHARED_SECRET);

    try {
      const response = await fetch(upstream, {
        method: request.method,
        headers,
        body: ["GET", "HEAD"].includes(request.method) ? undefined : request.body,
        redirect: "manual",
        signal: AbortSignal.timeout(12_000),
      });
      const outputHeaders = new Headers(response.headers);
      outputHeaders.set("cache-control", "no-store");
      outputHeaders.set("x-veqrivo-request-id", headers.get("x-veqrivo-request-id")!);
      return new Response(response.body, { status: response.status, headers: outputHeaders });
    } catch {
      return json({
        error: "The requested service is temporarily unavailable.",
        code: "UPSTREAM_UNAVAILABLE",
        request_id: headers.get("x-veqrivo-request-id"),
      }, 503);
    }
  },
};

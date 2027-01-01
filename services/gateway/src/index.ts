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

    const target = resolveTarget(url.pathname, env);
    if (!target) return json({ error: "Route not found", code: "GATEWAY_ROUTE_NOT_FOUND" }, 404);
    if (!request.headers.get("authorization")) {
      return json({ error: "Authentication required", code: "AUTH_REQUIRED" }, 401);
    }

    let targetUrl: URL;
    try {
      targetUrl = new URL(target);
      if (targetUrl.protocol !== "https:") throw new Error("HTTPS required");
    } catch {
      return json({ error: "Service is not configured", code: "SERVICE_UNAVAILABLE" }, 503);
    }

    const prefix = routes.find((item) => url.pathname.startsWith(item.prefix))!.prefix;
    const suffix = url.pathname.slice(prefix.length);
    const upstream = new URL(suffix + url.search, targetUrl);
    const headers = new Headers(request.headers);
    headers.set("x-veqrivo-request-id", request.headers.get("x-request-id") || crypto.randomUUID());
    headers.delete("host");
    headers.delete("content-length");
    if (env.GATEWAY_SHARED_SECRET) headers.set("x-veqrivo-gateway-secret", env.GATEWAY_SHARED_SECRET);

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

export interface Env {
  SUPPORT_SERVICE_URL?: string;
  NOTIFICATION_SERVICE_URL?: string;
  GATEWAY_SHARED_SECRET?: string;
  ALLOWED_ORIGINS?: string;
}

const ALLOWED_METHODS = new Set(["GET", "HEAD", "POST", "PUT", "PATCH", "DELETE"]);
const ALLOWED_HEADERS = "authorization, apikey, content-type, x-client-info, x-request-id";

const json = (body: unknown, status = 200, extra: HeadersInit = {}) => {
  const headers = new Headers(extra);
  headers.set("content-type", "application/json; charset=utf-8");
  headers.set("cache-control", "no-store");
  headers.set("x-content-type-options", "nosniff");
  return new Response(JSON.stringify(body), { status, headers });
};

const routes = [
  { prefix: "/api/support/", target: "support" as const },
  { prefix: "/api/notifications/", target: "notifications" as const },
];

function allowedOrigins(env: Env): Set<string> {
  return new Set((env.ALLOWED_ORIGINS || "").split(",").map((v) => v.trim()).filter(Boolean));
}

function resolveTarget(pathname: string, env: Env): string | null {
  const route = routes.find((item) => pathname.startsWith(item.prefix));
  if (!route) return null;
  const origin = route.target === "support" ? env.SUPPORT_SERVICE_URL : env.NOTIFICATION_SERVICE_URL;
  return origin || null;
}

export async function handleRequest(request: Request, env: Env): Promise<Response> {
  const url = new URL(request.url);
  if (url.pathname === "/healthz" && request.method === "GET") {
    return json({ ok: true, service: "veqrivo-api-gateway" });
  }
  if (url.pathname === "/readyz" && request.method === "GET") {
    const validUpstream = (value?: string) => {
      try {
        const parsed = new URL(value || "");
        return parsed.protocol === "https:" && !parsed.username && !parsed.password && !parsed.search && !parsed.hash;
      } catch {
        return false;
      }
    };
    const ready = Boolean(
      env.GATEWAY_SHARED_SECRET && env.GATEWAY_SHARED_SECRET.length >= 32 &&
      allowedOrigins(env).size > 0 &&
      validUpstream(env.SUPPORT_SERVICE_URL) &&
      validUpstream(env.NOTIFICATION_SERVICE_URL)
    );
    return json({ ready }, ready ? 200 : 503);
  }
  const origin = request.headers.get("origin");
  const origins = allowedOrigins(env);
  const corsOrigin = origin && origins.has(origin) ? origin : null;

  if (origin && !corsOrigin) {
    return json({ error: "Origin is not allowed", code: "ORIGIN_NOT_ALLOWED" }, 403);
  }

  if (request.method === "OPTIONS") {
    if (!corsOrigin) return json({ error: "CORS is not configured for this origin", code: "CORS_NOT_CONFIGURED" }, 403);
    return new Response(null, {
      status: 204,
      headers: {
        "access-control-allow-origin": corsOrigin,
        "access-control-allow-methods": [...ALLOWED_METHODS, "OPTIONS"].join(","),
        "access-control-allow-headers": ALLOWED_HEADERS,
        "access-control-max-age": "600",
        "vary": "Origin",
      },
    });
  }

  if (!ALLOWED_METHODS.has(request.method)) {
    return json({ error: "Method not allowed", code: "METHOD_NOT_ALLOWED" }, 405, { allow: [...ALLOWED_METHODS].join(", ") });
  }

  const route = routes.find((item) => url.pathname.startsWith(item.prefix));
  const target = resolveTarget(url.pathname, env);
  if (!route || !target) return json({ error: "Route not found", code: "GATEWAY_ROUTE_NOT_FOUND" }, 404);
  if (!request.headers.get("authorization")) {
    return json({ error: "Authentication required", code: "AUTH_REQUIRED" }, 401);
  }
  if (!env.GATEWAY_SHARED_SECRET || env.GATEWAY_SHARED_SECRET.length < 32) {
    return json({ error: "Gateway authentication is not configured", code: "GATEWAY_AUTH_NOT_CONFIGURED" }, 503);
  }

  let targetUrl: URL;
  try {
    targetUrl = new URL(target);
    if (targetUrl.protocol !== "https:" || targetUrl.username || targetUrl.password ||
      targetUrl.search || targetUrl.hash) {
      throw new Error("A credential-free HTTPS upstream base URL is required");
    }
  } catch {
    return json({ error: "Service is not configured", code: "SERVICE_UNAVAILABLE" }, 503);
  }

  const suffix = url.pathname.slice(route.prefix.length);
  let upstream: URL;
  try {
    const base = new URL(targetUrl.href.endsWith("/") ? targetUrl.href : targetUrl.href + "/");
    upstream = new URL(suffix + url.search, base);
    if (upstream.origin !== targetUrl.origin || upstream.protocol !== "https:") {
      return json({ error: "Invalid upstream path", code: "INVALID_UPSTREAM_PATH" }, 400);
    }
  } catch {
    return json({ error: "Invalid upstream path", code: "INVALID_UPSTREAM_PATH" }, 400);
  }

  const requestId = request.headers.get("x-request-id") || crypto.randomUUID();
  const headers = new Headers(request.headers);
  headers.set("x-veqrivo-request-id", requestId);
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
    outputHeaders.set("x-content-type-options", "nosniff");
    outputHeaders.set("x-veqrivo-request-id", requestId);
    outputHeaders.delete("set-cookie");
    if (corsOrigin) {
      outputHeaders.set("access-control-allow-origin", corsOrigin);
      outputHeaders.set("vary", "Origin");
    }
    return new Response(response.body, { status: response.status, headers: outputHeaders });
  } catch {
    return json({
      error: "The requested service is temporarily unavailable.",
      code: "UPSTREAM_UNAVAILABLE",
      request_id: requestId,
    }, 503, corsOrigin ? { "access-control-allow-origin": corsOrigin, "vary": "Origin" } : {});
  }
}

export default { fetch: handleRequest };

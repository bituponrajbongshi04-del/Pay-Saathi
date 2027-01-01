import { assertEquals, assertStringIncludes } from "jsr:@std/assert@1";
import { handleRequest, type Env } from "./index.ts";

const baseEnv: Env = {
  SUPPORT_SERVICE_URL: "https://support-preview.example.workers.dev/",
  NOTIFICATION_SERVICE_URL: "https://notify-preview.example.workers.dev/",
  GATEWAY_SHARED_SECRET: "test-secret-that-is-long-enough-for-validation",
  ALLOWED_ORIGINS: "https://preview.veqrivo.example",
};

Deno.test("serves a liveness endpoint without exposing configuration", async () => {
  const response = await handleRequest(new Request("https://gateway.example/healthz"), {});
  assertEquals(response.status, 200);
  assertEquals((await response.json()).ok, true);
});

Deno.test("readiness fails closed until all required settings exist", async () => {
  const response = await handleRequest(new Request("https://gateway.example/readyz"), {});
  assertEquals(response.status, 503);
  assertEquals((await response.json()).ready, false);
});

Deno.test("readiness succeeds with valid preview configuration", async () => {
  const response = await handleRequest(new Request("https://gateway.example/readyz"), baseEnv);
  assertEquals(response.status, 200);
  assertEquals((await response.json()).ready, true);
});

Deno.test("rejects requests without a bearer authorization header", async () => {
  const response = await handleRequest(new Request("https://gateway.example/api/support/tickets"), baseEnv);
  assertEquals(response.status, 401);
  assertEquals((await response.json()).code, "AUTH_REQUIRED");
});

Deno.test("fails closed when the gateway secret is missing or too short", async () => {
  const response = await handleRequest(
    new Request("https://gateway.example/api/support/tickets", { headers: { authorization: "Bearer test" } }),
    { ...baseEnv, GATEWAY_SHARED_SECRET: "short" },
  );
  assertEquals(response.status, 503);
  assertEquals((await response.json()).code, "GATEWAY_AUTH_NOT_CONFIGURED");
});

Deno.test("rejects unapproved browser origins and preflights", async () => {
  const response = await handleRequest(new Request("https://gateway.example/api/support/tickets", {
    method: "OPTIONS",
    headers: { origin: "https://attacker.example", "access-control-request-method": "POST" },
  }), baseEnv);
  assertEquals(response.status, 403);
  assertEquals((await response.json()).code, "ORIGIN_NOT_ALLOWED");
});

Deno.test("rejects unsupported methods", async () => {
  const response = await handleRequest(new Request("https://gateway.example/api/support/tickets", {
    method: "FOO",
    headers: { authorization: "Bearer test" },
  }), baseEnv);
  assertEquals(response.status, 405);
});

Deno.test("blocks an upstream-origin escape attempt", async () => {
  const originalFetch = globalThis.fetch;
  let called = false;
  globalThis.fetch = async () => {
    called = true;
    return new Response("unexpected");
  };
  try {
    const response = await handleRequest(new Request("https://gateway.example/api/support///attacker.example", {
      headers: { authorization: "Bearer test" },
    }), baseEnv);
    assertEquals(response.status, 400);
    assertEquals((await response.json()).code, "INVALID_UPSTREAM_PATH");
    assertEquals(called, false);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

Deno.test("does not forward to non-HTTPS upstreams", async () => {
  const response = await handleRequest(new Request("https://gateway.example/api/support/tickets", {
    headers: { authorization: "Bearer test" },
  }), { ...baseEnv, SUPPORT_SERVICE_URL: "http://127.0.0.1:8787" });
  assertEquals(response.status, 503);
});

Deno.test("forwards authenticated requests with a gateway secret and correlation ID", async () => {
  const originalFetch = globalThis.fetch;
  let seenUrl = "";
  let seenSecret = "";
  let seenRequestId = "";
  globalThis.fetch = async (input: RequestInfo | URL, init?: RequestInit) => {
    seenUrl = String(input);
    const headers = new Headers(init?.headers);
    seenSecret = headers.get("x-veqrivo-gateway-secret") || "";
    seenRequestId = headers.get("x-veqrivo-request-id") || "";
    return new Response(JSON.stringify({ ok: true }), { status: 200 });
  };
  try {
    const response = await handleRequest(new Request("https://gateway.example/api/support/tickets?limit=5", {
      method: "GET",
      headers: {
        authorization: "Bearer user-token",
        origin: "https://preview.veqrivo.example",
        "x-request-id": "request-test-123",
      },
    }), baseEnv);
    assertEquals(response.status, 200);
    assertEquals(seenUrl, "https://support-preview.example.workers.dev/tickets?limit=5");
    assertEquals(seenSecret, baseEnv.GATEWAY_SHARED_SECRET);
    assertEquals(seenRequestId, "request-test-123");
    assertEquals(response.headers.get("x-veqrivo-request-id"), "request-test-123");
    assertStringIncludes(response.headers.get("access-control-allow-origin") || "", "preview.veqrivo.example");
  } finally {
    globalThis.fetch = originalFetch;
  }
});

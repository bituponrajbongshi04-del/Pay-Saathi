import { assertEquals } from "jsr:@std/assert@1";
import worker, { classify, type Env } from "./index.ts";

const env: Env = {
  SUPABASE_URL: "https://project.supabase.co",
  SUPABASE_ANON_KEY: "test-anon",
  SUPABASE_SERVICE_ROLE_KEY: "test-service",
  GATEWAY_SHARED_SECRET: "a-long-preview-secret-value-at-least-32-chars",
};

Deno.test("support service liveness does not expose configuration", async () => {
  const response = await worker.fetch(new Request("https://support.test/healthz"), env);
  assertEquals(response.status, 200);
  assertEquals((await response.json()).service, "veqrivo-support-preview");
});

Deno.test("support readiness fails when server credentials are missing", async () => {
  const response = await worker.fetch(new Request("https://support.test/readyz"), { ...env, SUPABASE_SERVICE_ROLE_KEY: "" });
  assertEquals(response.status, 503);
});

Deno.test("support routes reject invalid gateway shared secret", async () => {
  const response = await worker.fetch(new Request("https://support.test/triage", {
    method: "POST",
    headers: { "content-type": "application/json", authorization: "Bearer invalid", "x-veqrivo-gateway-secret": "wrong" },
    body: JSON.stringify({ event: "ticket_created", ticket_id: "00000000-0000-0000-0000-000000000000" }),
  }), env);
  assertEquals(response.status, 403);
});

Deno.test("support service rejects unknown paths", async () => {
  const response = await worker.fetch(new Request("https://support.test/other"), env);
  assertEquals(response.status, 404);
});

Deno.test("support triage sends payment and security risks to a human", () => {
  const payment = classify("My wallet payment was deducted twice");
  assertEquals(payment.category, "payments");
  assertEquals(payment.status, "needs_agent");
  assertEquals(payment.priority, "high");
  const security = classify("My account was hacked");
  assertEquals(security.category, "security");
  assertEquals(security.priority, "urgent");
  assertEquals(security.status, "needs_agent");
});

Deno.test("support triage gives safe account-access guidance without asking for OTP", () => {
  const result = classify("I forgot password and cannot login");
  assertEquals(result.category, "account_access");
  assertEquals(result.status, "self_service");
  assertEquals(result.response?.includes("Never share your password or OTP"), true);
});

Deno.test("support triage routes unknown issues to a human", () => {
  const result = classify("Please investigate an unusual issue");
  assertEquals(result.category, "general");
  assertEquals(result.status, "needs_agent");
  assertEquals(result.response, null);
});

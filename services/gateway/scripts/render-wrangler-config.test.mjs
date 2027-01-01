import test from "node:test";
import assert from "node:assert/strict";
import { renderConfig } from "./render-wrangler-config.mjs";

const valid = {
  VEQRIVO_SUPPORT_SERVICE_URL: "https://support-preview.example.workers.dev",
  VEQRIVO_NOTIFICATION_SERVICE_URL: "https://notifications-preview.example.workers.dev/",
  VEQRIVO_ALLOWED_ORIGINS: "https://preview.veqrivo.example,https://admin-preview.veqrivo.example",
};

test("renders isolated preview worker config with HTTPS upstreams", () => {
  const result = renderConfig(valid);
  assert.match(result, /name = "veqrivo-api-gateway-preview"/);
  assert.match(result, /workers_dev = true/);
  assert.match(result, /https:\/\/support-preview\.example\.workers\.dev\//);
  assert.match(result, /ALLOWED_ORIGINS/);
});

test("rejects missing upstream configuration", () => {
  assert.throws(() => renderConfig({ ...valid, VEQRIVO_SUPPORT_SERVICE_URL: "" }), /Missing required/);
});

test("rejects insecure upstreams", () => {
  assert.throws(() => renderConfig({ ...valid, VEQRIVO_SUPPORT_SERVICE_URL: "http://localhost:8787" }), /HTTPS/);
});

test("rejects wildcard CORS", () => {
  assert.throws(() => renderConfig({ ...valid, VEQRIVO_ALLOWED_ORIGINS: "*" }), /Wildcard/);
});

test("rejects non-origin values in CORS allowlist", () => {
  assert.throws(() => renderConfig({ ...valid, VEQRIVO_ALLOWED_ORIGINS: "https://preview.veqrivo.example/path" }), /Invalid allowed origin/);
});

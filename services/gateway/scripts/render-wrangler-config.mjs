import { writeFileSync } from "node:fs";

function required(value, name) {
  if (typeof value !== "string" || value.trim() === "") {
    throw new Error(`Missing required environment value: ${name}`);
  }
  return value.trim();
}

function httpsBase(value, name) {
  const raw = required(value, name);
  const url = new URL(raw);
  if (url.protocol !== "https:" || url.username || url.password || url.search || url.hash) {
    throw new Error(`${name} must be a credential-free HTTPS base URL without query or fragment`);
  }
  if (!url.pathname.endsWith("/")) url.pathname += "/";
  return url.toString();
}

function allowedOrigins(value) {
  const raw = required(value, "VEQRIVO_ALLOWED_ORIGINS");
  const origins = raw.split(",").map((item) => item.trim()).filter(Boolean);
  if (!origins.length || origins.includes("*")) throw new Error("Wildcard/empty CORS origins are forbidden");
  for (const origin of origins) {
    const parsed = new URL(origin);
    if (parsed.protocol !== "https:" || parsed.origin !== origin || parsed.pathname !== "/" || parsed.search || parsed.hash) {
      throw new Error(`Invalid allowed origin: ${origin}`);
    }
  }
  return origins.join(",");
}

function tomlString(value) {
  return JSON.stringify(value);
}

export function renderConfig(env) {
  const support = httpsBase(env.VEQRIVO_SUPPORT_SERVICE_URL, "VEQRIVO_SUPPORT_SERVICE_URL");
  const notifications = httpsBase(env.VEQRIVO_NOTIFICATION_SERVICE_URL, "VEQRIVO_NOTIFICATION_SERVICE_URL");
  const origins = allowedOrigins(env.VEQRIVO_ALLOWED_ORIGINS);
  return [
    'name = "veqrivo-api-gateway-preview"',
    'main = "src/index.ts"',
    'compatibility_date = "2026-12-01"',
    "workers_dev = true",
    "",
    "[vars]",
    `SUPPORT_SERVICE_URL = ${tomlString(support)}`,
    `NOTIFICATION_SERVICE_URL = ${tomlString(notifications)}`,
    `ALLOWED_ORIGINS = ${tomlString(origins)}`,
    "",
  ].join("\n");
}

if (process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href) {
  const config = renderConfig(process.env);
  writeFileSync("wrangler.toml", config, { encoding: "utf8", mode: 0o600 });
  process.stdout.write("Generated preview-only Wrangler configuration. No secret values were written.\n");
}

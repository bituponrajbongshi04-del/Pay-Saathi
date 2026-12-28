/* PaySaathi central maintenance/access gate.
 * Runs before page content is shown. Public pages fail closed if status cannot be verified.
 * Admin routes are deliberately not wired to this file; keep admin emergency access separate.
 */
(() => {
  "use strict";
  const root = document.documentElement;
  const path = location.pathname.toLowerCase();
  const next = new URLSearchParams(location.search).get("next") || "";
  const isAdminLogin = /\/admin-login\.html$/.test(path) || (/\/login\.html$/.test(path) && /admin\.html$/i.test(next));
  const isAdminPanel = /\/(admin|admin-kyc)\.html$/.test(path);
  if (isAdminLogin || isAdminPanel) { root.classList.remove("ps-access-pending"); return; }

  const SUPABASE_URL = "https://hhqcycwfvxoxjizlbivv.supabase.co";
  const SUPABASE_KEY = "sb_publishable_NdrUA-ubf67oW5hiS-Yw4A_-r2xbJRV";
  const STATUS_URL = SUPABASE_URL + "/rest/v1/rpc/paysaathi_get_public_site_status";

  const style = document.createElement("style");
  style.textContent = `
    html.ps-access-pending body { visibility:hidden !important; }
    html.ps-access-pending { background:#f3f8fc !important; }
    #psMaintenanceGate { position:fixed; inset:0; z-index:2147483000; display:grid; place-items:center;
      padding:24px; overflow:auto; background:radial-gradient(circle at 85% 8%,#d9f3ff 0,transparent 34%),
      linear-gradient(145deg,#f8fcff,#edf6fc); color:#10243a; font-family:Inter,"Plus Jakarta Sans",system-ui,sans-serif; }
    #psMaintenanceGate * { box-sizing:border-box; }
    #psMaintenanceGate .psm-card { width:min(100%,460px); padding:clamp(25px,6vw,42px); text-align:center;
      border:1px solid #fff; border-radius:26px; background:#ffffffed; box-shadow:0 25px 80px #0b31501b; }
    #psMaintenanceGate .psm-mark { width:54px;height:54px;margin:0 auto 20px;display:grid;place-items:center;
      border-radius:18px;background:linear-gradient(145deg,#27b9e8,#0874bd 58%,#064b83);color:white;
      font-weight:950;letter-spacing:-1px;box-shadow:0 10px 25px #087fca35; }
    #psMaintenanceGate .psm-kicker { color:#087fca;font-size:10px;font-weight:900;letter-spacing:1.8px;text-transform:uppercase; }
    #psMaintenanceGate h1 { margin:10px 0 10px;font-size:clamp(25px,6vw,34px);line-height:1.15;letter-spacing:-1.1px;color:#092944; }
    #psMaintenanceGate p { margin:0;color:#62788b;font-size:13px;line-height:1.8; }
    #psMaintenanceGate .psm-status { display:flex;align-items:center;justify-content:center;gap:8px;margin:22px 0 0;
      padding:11px 13px;border-radius:12px;background:#f0f8fd;color:#42647d;font-size:11px;font-weight:800; }
    #psMaintenanceGate .psm-dot { width:8px;height:8px;border-radius:50%;background:#e3a52d;box-shadow:0 0 0 4px #e3a52d20; }
    #psMaintenanceGate button { margin-top:18px;min-height:44px;padding:0 20px;border:0;border-radius:12px;
      background:linear-gradient(110deg,#139de0,#07528d);color:#fff;font:inherit;font-size:12px;font-weight:800;cursor:pointer; }
    #psMaintenanceGate button:focus-visible { outline:3px solid #51bce7;outline-offset:3px; }
    @media(prefers-reduced-motion:reduce){#psMaintenanceGate *{animation:none!important;transition:none!important}}
  `;
  (document.head || root).appendChild(style);
  root.classList.add("ps-access-pending");

  let gateVisible = false;
  function showGate(title, message, statusText, retry) {
    gateVisible = true;
    const render = () => {
    document.body.innerHTML = "";
    root.classList.remove("ps-access-pending");
    const panel = document.createElement("main");
    panel.id = "psMaintenanceGate";
    const card = document.createElement("section");
    card.className = "psm-card";
    const mark = document.createElement("div");
    mark.className = "psm-mark";
    mark.textContent = "PS";
    const kicker = document.createElement("div");
    kicker.className = "psm-kicker";
    kicker.textContent = "PaySaathi";
    const heading = document.createElement("h1");
    heading.textContent = title;
    const copy = document.createElement("p");
    copy.textContent = message;
    const status = document.createElement("div");
    status.className = "psm-status";
    const dot = document.createElement("span");
    dot.className = "psm-dot";
    status.append(dot, document.createTextNode(statusText));
    card.append(mark, kicker, heading, copy, status);
    if (retry || statusText === "Scheduled maintenance in progress") {
      const button = document.createElement("button");
      button.type = "button";
      button.textContent = retry ? "Try again" : "Refresh PaySaathi";
      button.addEventListener("click", () => location.reload());
      card.append(button);
    }
    panel.append(card);
    document.body.append(panel);
    };
    if (document.body) render();
    else document.addEventListener("DOMContentLoaded", render, { once: true });
  }

  let checkInFlight = false;
  async function checkAvailability() {
    if (checkInFlight) return;
    checkInFlight = true;
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 8000);
    try {
      const response = await fetch(STATUS_URL, {
        method: "POST",
        headers: { apikey: SUPABASE_KEY, "Content-Type": "application/json" },
        body: "{}",
        cache: "no-store",
        credentials: "omit",
        signal: controller.signal
      });
      if (!response.ok) throw new Error("Site availability could not be verified.");
      const data = await response.json();
      if (!data || typeof data !== "object") throw new Error("Invalid site status response.");
      if (data.maintenance_mode === true) {
        if (!gateVisible) showGate("We’ll be back shortly", String(data.maintenance_message || "PaySaathi is undergoing scheduled maintenance. Please check back soon."), "Scheduled maintenance in progress", false);
        return;
      }
      if (gateVisible) {
        location.reload();
        return;
      }
      root.classList.remove("ps-access-pending");
    } catch (_) {
      if (!gateVisible) showGate("We’re checking things", "PaySaathi could not verify that the service is available right now. For your security, this page is temporarily paused. Please try again.", "Unable to verify service status", true);
    } finally {
      clearTimeout(timeout);
      checkInFlight = false;
    }
  }

  checkAvailability();
  window.setInterval(() => {
    if (document.visibilityState === "visible") checkAvailability();
  }, 15000);
  window.addEventListener("focus", checkAvailability, { passive: true });
  window.addEventListener("pageshow", checkAvailability, { passive: true });
  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "visible") checkAvailability();
  }, { passive: true });
})();

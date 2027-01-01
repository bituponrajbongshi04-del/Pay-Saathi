import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

type Ticket = {
  id: string; user_id: string; assigned_agent: string | null; subject: string;
  message: string; status: string; tenant_id: string | null;
  triage_status?: string; triage_processed_at?: string | null;
};

function classify(text: string) {
  const t = text.toLowerCase();
  // Safety, money movement, identity and account-compromise issues always go to a human.
  if (/(fraud|hacked|hack(ed)?|stolen|unauthori[sz]ed|phish|account compromise|duplicate debit|charged twice|money (was )?deducted|wrong (upi|bank|account|recipient|amount)|refund|chargeback|payment|transaction|wallet|upi|kyc|blocked account|account blocked|identity verification|data breach|security)/i.test(t)) {
    return { category: /(fraud|hacked|stolen|unauthori[sz]ed|phish|compromise|security|data breach)/i.test(t) ? "security" : /(kyc|identity verification|blocked account|account blocked)/i.test(t) ? "account_review" : "payments", priority: /(fraud|hacked|stolen|unauthori[sz]ed|phish|compromise|security|data breach)/i.test(t) ? "urgent" : "high", status: "needs_agent", response: null };
  }
  if (/(forgot password|reset password|can't log ?in|cannot log ?in|unable to log ?in|sign.?in|login|password reset|otp not received|did not receive otp|verification code not received)/i.test(t)) {
    return { category: "account_access", priority: "low", status: "self_service", response: "Veqrivo quick check — account access:\n1. Confirm you are using the email address registered with your account.\n2. Check Spam/Junk and wait a minute before requesting a new reset email or code.\n3. Reopen the latest email and use its newest link/code only.\n4. If you can sign in, update your password from your account settings.\nNever share your password or OTP with anyone, including support. We have not changed your account. If these steps do not work, reply to this ticket and it will be sent to a support agent." };
  }
  if (/(app|website|page|screen|dashboard|button|loading|load|blank|not opening|not open|crash|display|refresh|error|slow)/i.test(t)) {
    return { category: "technical_help", priority: "low", status: "self_service", response: "Veqrivo quick check — website/app issue:\n1. Check your internet connection and reload the page once.\n2. Close duplicate tabs and reopen the latest Veqrivo page.\n3. Update your browser and try again in a private/incognito tab.\n4. If you have unsaved information, do not clear app/browser data.\nIf the issue continues, reply with your phone/browser model and a screenshot (hide personal or payment details). Your ticket will then go to a support agent." };
  }
  if (/(where|how to|find|locate|use|navigate|service|dashboard|menu)/i.test(t)) {
    return { category: "how_to", priority: "low", status: "self_service", response: "Veqrivo quick guide:\nOpen your Dashboard and choose the relevant service from the Services area. Check the service instructions before submitting any details. If the option is missing or the steps do not match your screen, reply to this ticket and a support agent will help." };
  }
  return { category: "general", priority: "normal", status: "needs_agent", response: null };
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anonKey || !serviceKey) return json({ error: "Server configuration is incomplete" }, 500);
  const authHeader = req.headers.get("Authorization");
  if (!authHeader) return json({ error: "Sign in required" }, 401);
  const userClient = createClient(url, anonKey, { global: { headers: { Authorization: authHeader } } });
  const { data: authData, error: authError } = await userClient.auth.getUser();
  if (authError || !authData.user) return json({ error: "Invalid session" }, 401);
  let body: { event?: string; ticket_id?: string; message_id?: string };
  try { body = await req.json(); } catch { return json({ error: "Invalid JSON body" }, 400); }
  const event = String(body.event || "");
  const ticketId = String(body.ticket_id || "");
  if (!["ticket_created", "customer_replied"].includes(event) || !/^[0-9a-f-]{36}$/i.test(ticketId)) return json({ error: "Invalid triage request" }, 400);

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: ticket, error: ticketError } = await admin.from("ps_tickets")
    .select("id,user_id,assigned_agent,subject,message,status,tenant_id,triage_status,triage_processed_at")
    .eq("id", ticketId).maybeSingle();
  if (ticketError || !ticket) return json({ error: "Ticket not found" }, 404);
  if (ticket.user_id !== authData.user.id) return json({ error: "Only the ticket owner can request automatic triage" }, 403);

  if (event === "customer_replied") {
    if (!body.message_id || !/^[0-9a-f-]{36}$/i.test(body.message_id)) return json({ error: "Valid message_id required" }, 400);
    const { data: message } = await admin.from("ps_ticket_messages").select("id,sender_id,ticket_id")
      .eq("id", body.message_id).eq("ticket_id", ticketId).maybeSingle();
    if (!message || message.sender_id !== authData.user.id) return json({ error: "Customer reply not verified" }, 403);
    if (ticket.triage_status !== "self_service" || ticket.status === "closed") return json({ escalated: false, reason: "No self-service ticket awaiting escalation" });
    const staffQuery = admin.from("paysaathi_support_staff").select("user_id,created_at")
      .eq("status", "active").eq("availability", "available");
    const { data: staff, error: staffError } = ticket.tenant_id
      ? await staffQuery.eq("tenant_id", ticket.tenant_id).order("created_at", { ascending: true })
      : await staffQuery.is("tenant_id", null).order("created_at", { ascending: true });
    if (staffError) return json({ error: "Could not check agent availability" }, 500);
    let selected: string | null = null;
    let selectedCount = Number.POSITIVE_INFINITY;
    for (const person of staff || []) {
      let countQuery = admin.from("ps_tickets").select("id", { count: "exact", head: true })
        .eq("assigned_agent", person.user_id).neq("status", "closed");
      countQuery = ticket.tenant_id ? countQuery.eq("tenant_id", ticket.tenant_id) : countQuery.is("tenant_id", null);
      const { count, error } = await countQuery;
      if (!error && (count ?? 0) < selectedCount) {
        selected = person.user_id;
        selectedCount = count ?? 0;
      }
    }
    const { error: updateError } = await admin.from("ps_tickets").update({
      assigned_agent: selected,
      triage_status: "escalated",
      triage_priority: "normal",
      triage_response: null,
      triage_processed_at: new Date().toISOString(),
    }).eq("id", ticketId);
    if (updateError) return json({ error: "Ticket reply saved, but escalation update failed" }, 500);
    return json({ escalated: true, assigned: Boolean(selected) });
  }

  const { data: setting } = await admin.from("paysaathi_site_settings").select("setting_value")
    .eq("setting_key", "support_auto_triage_enabled").maybeSingle();
  const enabled = setting?.setting_value === true;
  if (!enabled) {
    await admin.from("ps_tickets").update({ triage_status: "disabled", triage_processed_at: new Date().toISOString() }).eq("id", ticketId);
    return json({ enabled: false, triage: "disabled" });
  }
  if (ticket.triage_processed_at) return json({ enabled: true, duplicate: true, triage: ticket.triage_status });
  const result = classify(String(ticket.subject || "") + "\n" + String(ticket.message || ""));
  const patch: Record<string, unknown> = {
    triage_category: result.category,
    triage_priority: result.priority,
    triage_status: result.status,
    triage_response: result.response,
    triage_processed_at: new Date().toISOString(),
  };
  if (result.status === "self_service") patch.assigned_agent = null;
  const { error: updateError } = await admin.from("ps_tickets").update(patch).eq("id", ticketId);
  if (updateError) return json({ error: "Ticket saved, but automatic triage could not be recorded" }, 500);
  return json({ enabled: true, ...result });
});

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

const esc = (value: unknown) => String(value ?? "").replace(/[&<>"']/g, (c) =>
  ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!
);

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const resendKey = Deno.env.get("RESEND_API_KEY");
  const from = Deno.env.get("RESEND_FROM_EMAIL");
  if (!url || !anonKey || !serviceKey) return json({ error: "Server authentication is not configured" }, 500);
  if (!resendKey || !from) return json({ error: "Email delivery is not configured. Set RESEND_API_KEY and RESEND_FROM_EMAIL." }, 503);

  const authHeader = req.headers.get("Authorization");
  if (!authHeader) return json({ error: "Sign in required" }, 401);

  const userClient = createClient(url, anonKey, { global: { headers: { Authorization: authHeader } } });
  const { data: authData, error: authError } = await userClient.auth.getUser();
  const caller = authData.user;
  if (authError || !caller) return json({ error: "Invalid session" }, 401);

  let body: Record<string, unknown>;
  try {
    const parsed = await req.json();
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error("Invalid body");
    body = parsed as Record<string, unknown>;
  } catch {
    return json({ error: "Provide a valid JSON request" }, 400);
  }

  const event = String(body.event ?? "");
  const ticketId = String(body.ticket_id ?? "");
  const messageId = body.message_id ? String(body.message_id) : null;
  if (!["ticket_created", "ticket_assigned", "reply"].includes(event) || !/^[0-9a-f-]{36}$/i.test(ticketId)) {
    return json({ error: "Invalid support notification event" }, 400);
  }
  if (event === "reply" && (!messageId || !/^[0-9a-f-]{36}$/i.test(messageId))) {
    return json({ error: "A valid message_id is required for reply notifications" }, 400);
  }

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: callerProfile } = await admin.from("ps_profiles")
    .select("id,full_name,email,role,status").eq("id", caller.id).maybeSingle();
  if (!callerProfile || callerProfile.status !== "active") return json({ error: "Active account required" }, 403);

  const { data: ticket, error: ticketError } = await admin.from("ps_tickets")
    .select("id,user_id,assigned_agent,subject,message,status")
    .eq("id", ticketId).maybeSingle();
  if (ticketError || !ticket) return json({ error: "Ticket not found" }, 404);

  const { data: branding } = await admin.from("paysaathi_branding_config")
    .select("config").eq("id", 1).maybeSingle();
  const supportEmail = String(branding?.config?.support_email ?? "").trim().toLowerCase();
  const appUrl = Deno.env.get("PAYSAATHI_APP_URL") || "https://bituponrajbongshi04-del.github.io/Pay-Saathi/contact-support.html";

  const getUserEmail = async (id: string | null) => {
    if (!id) return { email: "", name: "" };
    const { data: profile } = await admin.from("ps_profiles").select("email,full_name").eq("id", id).maybeSingle();
    let email = String(profile?.email ?? "").trim().toLowerCase();
    let name = String(profile?.full_name ?? "").trim();
    if (!email) {
      const { data } = await admin.auth.admin.getUserById(id);
      email = String(data.user?.email ?? "").trim().toLowerCase();
      if (!name) name = String(data.user?.user_metadata?.full_name ?? "").trim();
    }
    return { email, name };
  };

  let recipients: { email: string; name: string; subject: string; heading: string; intro: string; preview: string }[] = [];
  const customer = await getUserEmail(ticket.user_id);
  if (!customer.email) return json({ error: "Customer email address is not available for this ticket" }, 422);

  if (event === "ticket_created") {
    if (ticket.user_id !== caller.id) return json({ error: "Only the ticket owner can trigger this notification" }, 403);
    recipients.push({
      email: customer.email, name: customer.name, subject: `We received your PaySaathi support request`,
      heading: "Your support request is received",
      intro: "Thanks for contacting PaySaathi. Your ticket has been created and our support team will review it.",
      preview: String(ticket.message ?? "").slice(0, 600),
    });
    if (supportEmail && supportEmail !== customer.email) recipients.push({
      email: supportEmail, name: "PaySaathi Support", subject: `New support ticket: ${String(ticket.subject ?? "Customer request")}`,
      heading: "A new support ticket needs attention",
      intro: `A customer has submitted a new request. Ticket ID: ${ticket.id}`,
      preview: String(ticket.message ?? "").slice(0, 900),
    });
  }

  if (event === "ticket_assigned") {
    if (callerProfile.role !== "admin") return json({ error: "Only an administrator can send assignment notifications" }, 403);
    if (!ticket.assigned_agent) return json({ error: "Assign this ticket to an agent first" }, 409);
    const assigned = await getUserEmail(ticket.assigned_agent);
    if (!assigned.name) assigned.name = "PaySaathi Support Agent";
    recipients.push({
      email: customer.email, name: customer.name, subject: "A support agent has been assigned to your PaySaathi ticket",
      heading: "Your support agent is assigned",
      intro: `Your request is now assigned to <strong>${esc(assigned.name)}</strong>. You can continue the conversation from My Support Requests.`,
      preview: `Ticket: ${String(ticket.subject ?? "Support request")} · ID: ${ticket.id}`,
    });
    if (assigned.email && assigned.email !== customer.email) recipients.push({
      email: assigned.email, name: assigned.name, subject: "A PaySaathi support ticket has been assigned to you",
      heading: "A ticket has been assigned to you",
      intro: `You are now responsible for replying to this customer support request.`,
      preview: `Ticket: ${String(ticket.subject ?? "Support request")} · Customer: ${customer.name || "Customer"} · ID: ${ticket.id}`,
    });
  }

  if (event === "reply") {
    const { data: message, error: messageError } = await admin.from("ps_ticket_messages")
      .select("id,ticket_id,sender_id,message").eq("id", messageId).eq("ticket_id", ticketId).maybeSingle();
    if (messageError || !message || message.sender_id !== caller.id) return json({ error: "Reply message not found or not sent by this account" }, 403);

    if (caller.id === ticket.user_id) {
      let targetEmail = supportEmail;
      let targetName = "PaySaathi Support Desk";
      if (ticket.assigned_agent) {
        const assigned = await getUserEmail(ticket.assigned_agent);
        targetEmail = assigned.email || targetEmail;
        targetName = assigned.name || "Assigned support agent";
      }
      if (!targetEmail) return json({ error: "No support email or assigned agent email is configured" }, 422);
      recipients.push({
        email: targetEmail, name: targetName, subject: "New customer reply on a PaySaathi support ticket",
        heading: "A customer replied to a support ticket",
        intro: `A customer has replied to ticket ${ticket.id} (${esc(ticket.subject)}).`,
        preview: String(message.message ?? "").slice(0, 900),
      });
    } else if (caller.id === ticket.assigned_agent || callerProfile.role === "admin") {
      recipients.push({
        email: customer.email, name: customer.name, subject: "New reply from PaySaathi Support",
        heading: "PaySaathi Support has replied",
        intro: `There is a new reply on your ticket: <strong>${esc(ticket.subject)}</strong>.`,
        preview: String(message.message ?? "").slice(0, 900),
      });
    } else {
      return json({ error: "This account is not allowed to notify this ticket" }, 403);
    }
  }

  const eventKey = event === "reply" ? String(messageId) : event === "ticket_assigned" ? `${ticketId}:${ticket.assigned_agent}` : ticketId;
  const results: { recipient: string; status: string }[] = [];
  for (const recipient of recipients) {
    let logId = "";
    const { data: inserted, error: insertError } = await admin.from("ps_ticket_email_notifications").insert({
      ticket_id: ticketId, message_id: messageId, event_type: event,
      event_key: eventKey, recipient_email: recipient.email, status: "pending",
    }).select("id").single();
    if (insertError) {
      if (insertError.code !== "23505") {
        results.push({ recipient: recipient.email, status: "queue_error" });
        continue;
      }
      let existingQuery = admin.from("ps_ticket_email_notifications")
        .select("id,status").eq("event_type", event).eq("event_key", eventKey)
        .eq("recipient_email", recipient.email);
      const { data: existing } = await existingQuery.maybeSingle();
      if (existing?.status === "sent") {
        results.push({ recipient: recipient.email, status: "already_sent" });
        continue;
      }
      if (!existing?.id) {
        results.push({ recipient: recipient.email, status: "queue_error" });
        continue;
      }
      logId = existing.id;
      await admin.from("ps_ticket_email_notifications")
        .update({ status: "pending", error_message: null }).eq("id", logId);
    } else {
      logId = inserted.id;
    }

    const textBody = `${recipient.heading}\n\n${recipient.intro.replace(/<[^>]*>/g, "")}\n\n${recipient.preview}\n\nOpen PaySaathi: ${appUrl}\nTicket ID: ${ticketId}`;
    const htmlBody = `<!doctype html><html><body style="margin:0;background:#f4f7fb;font-family:Arial,sans-serif;color:#172b4d"><div style="max-width:620px;margin:28px auto;background:#fff;border:1px solid #e6ebf2;border-radius:16px;overflow:hidden"><div style="padding:22px 26px;background:#1456d9;color:#fff"><div style="font-size:13px;opacity:.85">PAYSAATHI SUPPORT</div><h2 style="margin:8px 0 0;font-size:22px">${esc(recipient.heading)}</h2></div><div style="padding:26px"><p style="line-height:1.6">${recipient.intro}</p><div style="margin:18px 0;padding:14px;background:#f5f8fc;border-radius:10px;white-space:pre-wrap;line-height:1.55">${esc(recipient.preview)}</div><p style="font-size:12px;color:#64748b">Ticket ID: ${esc(ticketId)}</p><a href="${esc(appUrl)}" style="display:inline-block;padding:12px 18px;background:#1456d9;color:white;text-decoration:none;border-radius:9px;font-weight:700">Open PaySaathi Support</a></div></div></body></html>`;
    try {
      const response = await fetch("https://api.resend.com/emails", {
        method: "POST",
        headers: { Authorization: `Bearer ${resendKey}`, "Content-Type": "application/json" },
        body: JSON.stringify({ from, to: [recipient.email], subject: recipient.subject, html: htmlBody, text: textBody }),
      });
      const provider = await response.json().catch(() => ({}));
      await admin.from("ps_ticket_email_notifications").update({
        status: response.ok ? "sent" : "failed",
        provider_id: provider.id ?? null,
        error_message: response.ok ? null : String(provider.message ?? provider.error ?? "Email provider error").slice(0, 500),
        sent_at: response.ok ? new Date().toISOString() : null,
      }).eq("id", logId);
      results.push({ recipient: recipient.email, status: response.ok ? "sent" : "failed" });
    } catch {
      await admin.from("ps_ticket_email_notifications").update({
        status: "failed", error_message: "Unexpected email delivery error",
      }).eq("id", logId);
      results.push({ recipient: recipient.email, status: "failed" });
    }
  }

  const failed = results.some((r) => r.status === "failed" || r.status === "queue_error");
  return json({ success: !failed, event, results }, failed ? 502 : 200);
});
const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed." }, 405);
  if (!req.headers.get("Authorization")) return json({ error: "Sign in before starting checkout." }, 401);

  // Fail closed until provider onboarding, server-side credentials, order
  // creation and signed webhook/callback verification are configured.
  // Never credit a wallet based on a client-supplied amount or redirect alone.
  return json({
    success: false,
    code: "PAYMENT_PROVIDER_NOT_CONFIGURED",
    error: "Secure payment checkout is not enabled yet. No payment was initiated and no wallet balance was changed.",
  }, 503);
});
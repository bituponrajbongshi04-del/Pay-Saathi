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

  // Retired: the former endpoint accepted a caller-supplied userId and amount
  // and could mutate wallet balances without verified provider payment proof.
  // Wallet credits must only follow a signed, server-verified provider event.
  return json({
    success: false,
    code: "LEGACY_WALLET_MUTATION_DISABLED",
    error: "This legacy wallet endpoint has been disabled for security. No wallet balance or transaction was changed.",
  }, 410);
});
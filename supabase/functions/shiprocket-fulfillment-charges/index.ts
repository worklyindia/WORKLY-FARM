import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-fulfillment-webhook-token",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);

  try {
    const url = Deno.env.get("SUPABASE_URL");
    const anon = Deno.env.get("SUPABASE_ANON_KEY");
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !anon || !service) throw new Error("Supabase function secrets are incomplete.");

    const payload = await req.json();
    const webhookSecret = Deno.env.get("SHIPROCKET_FULFILLMENT_CHARGE_WEBHOOK_TOKEN");
    const suppliedWebhookSecret = req.headers.get("x-fulfillment-webhook-token");
    let authorizedByWebhook = Boolean(webhookSecret && suppliedWebhookSecret && webhookSecret === suppliedWebhookSecret);
    let adminUserId: string | null = null;

    if (!authorizedByWebhook) {
      const authorization = req.headers.get("Authorization");
      if (!authorization) return reply({ error: "Admin sign-in or configured fulfillment webhook token required." }, 401);
      const caller = createClient(url, anon, {
        global: { headers: { Authorization: authorization } },
        auth: { persistSession: false, autoRefreshToken: false },
      });
      const { data, error } = await caller.auth.getUser();
      if (error || !data.user) return reply({ error: "Invalid session." }, 401);
      const db = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });
      const { data: profile, error: profileError } = await db.from("profiles").select("role").eq("id", data.user.id).maybeSingle();
      if (profileError || profile?.role !== "admin") return reply({ error: "Admin access required." }, 403);
      adminUserId = data.user.id;
    }

    const sellerId = String(payload.seller_id || "").trim();
    const invoiceRef = String(payload.provider_invoice_ref || payload.invoice_number || "").trim();
    const charges = Array.isArray(payload.charges) ? payload.charges : [payload];
    if (!sellerId || !invoiceRef || !charges.length) return reply({ error: "seller_id, invoice reference and at least one charge are required." }, 400);

    const db = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });
    const results = [];
    for (const item of charges) {
      const type = String(item.charge_type || "").trim().toLowerCase();
      const amount = Number(item.amount);
      const orderId = item.order_id ? String(item.order_id) : null;
      const shipmentId = item.shipment_id ? String(item.shipment_id) : null;
      if (!["storage", "pick_pack", "fulfillment", "dispatch", "other"].includes(type)) {
        return reply({ error: "Unsupported charge_type. Use storage, pick_pack, fulfillment, dispatch or other." }, 400);
      }
      if (!Number.isFinite(amount) || amount <= 0) return reply({ error: "Every charge must have a positive actual invoice amount." }, 400);
      if (type !== "storage" && !orderId) return reply({ error: "Order reference is required for pick/pack, fulfilment and dispatch charges." }, 400);

      const rawCharge = {
        source: authorizedByWebhook ? "authenticated_fulfillment_webhook" : "admin_verified_invoice",
        invoice_reference: invoiceRef,
        invoice_date: payload.invoice_date || null,
        currency: "INR",
        line_item: item,
        recorded_by: adminUserId,
      };
      const { data, error } = await db.rpc("apply_confirmed_seller_fulfillment_charge", {
        p_seller_id: sellerId,
        p_order_id: orderId,
        p_shipment_id: shipmentId,
        p_charge_type: type,
        p_amount: amount,
        p_provider_invoice_ref: invoiceRef,
        p_raw_charge: rawCharge,
      });
      if (error) throw error;
      results.push(data);
    }
    return reply({ success: true, source: authorizedByWebhook ? "fulfillment_webhook" : "admin_verified_invoice", results });
  } catch (error) {
    console.error("shiprocket-fulfillment-charges", error);
    return reply({ error: error instanceof Error ? error.message : "Unable to record fulfillment charge." }, 400);
  }
});
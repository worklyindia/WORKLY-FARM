import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  try {
    const expected = Deno.env.get("SHIPROCKET_WEBHOOK_TOKEN");
    const supplied = req.headers.get("x-api-key");
    if (!expected || !supplied || supplied !== expected) return json({ error: "Unauthorized" }, 401);
    const payload = await req.json();
    const awb = String(payload.awb || payload.awb_code || "").trim();
    const status = String(payload.current_status || payload.shipment_status || payload.status || "").trim();
    if (!awb || !status) return json({ error: "awb and status are required" }, 422);
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: shipment, error: lookupError } = await db.from("shiprocket_shipments")
      .select("id,order_id").eq("awb_code", awb).maybeSingle();
    if (lookupError) throw lookupError;
    if (!shipment) return json({ received: true, matched: false });
    const timeText = payload.current_timestamp || payload.event_time || null;
    const eventTime = timeText && !Number.isNaN(Date.parse(timeText)) ? new Date(timeText).toISOString() : null;
    const location = String(payload.location || payload.current_location || "").trim() || null;
    const remarks = String(payload.remarks || payload.activity || "").trim() || null;
    const statusId = Number(payload.shipment_status_id || payload.current_status_id || 0) || null;
    await db.from("shiprocket_tracking_events").upsert({
      shipment_id: shipment.id, awb_code: awb, status, status_id: statusId,
      event_time: eventTime, location, remarks, payload,
    }, { onConflict: "awb_code,status,event_time,location", ignoreDuplicates: true });
    await db.from("shiprocket_shipments").update({
      current_status: status, current_status_id: statusId, raw_tracking: payload,
      etd: payload.etd && !Number.isNaN(Date.parse(payload.etd)) ? new Date(payload.etd).toISOString() : null,
      updated_at: new Date().toISOString(),
    }).eq("id", shipment.id);
    const normalized = status.toLowerCase();
    if (["delivered", "delivery completed", "successfully delivered"].includes(normalized)) {
      const { error } = await db.from("orders").update({ status: "delivered" }).eq("id", shipment.order_id);
      if (error) throw error;
    } else if (normalized.includes("transit") || normalized.includes("pickup") ||
      normalized.includes("picked") || normalized.includes("out for delivery") ||
      normalized.includes("reached") || normalized === "shipped" || normalized === "in transit") {
      const { error } = await db.from("orders").update({ status: "shipped" }).eq("id", shipment.order_id);
      if (error) throw error;
    }
    return json({ received: true, matched: true });
  } catch (error) {
    console.error("shiprocket-webhook:", error);
    return json({ error: error instanceof Error ? error.message : "Webhook processing failed" }, 500);
  }
});

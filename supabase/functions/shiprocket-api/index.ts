import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const base = "https://apiv2.shiprocket.in/v1/external";

async function getToken() {
  const email = Deno.env.get("SHIPROCKET_API_EMAIL");
  const password = Deno.env.get("SHIPROCKET_API_PASSWORD");
  if (!email || !password) throw new Error("Shiprocket credentials are not configured. Add SHIPROCKET_API_EMAIL and SHIPROCKET_API_PASSWORD in Supabase Secrets.");
  const response = await fetch(base + "/auth/login", {
    method: "POST", headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ email, password }),
  });
  const data = await response.json();
  if (!response.ok || !data.token) throw new Error(data.message || "Shiprocket authentication failed");
  return data.token as string;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const auth = req.headers.get("Authorization");
    if (!auth) return json({ error: "Sign in required" }, 401);
    const caller = createClient(url, anon, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
    const { data: userData, error: userError } = await caller.auth.getUser();
    if (userError || !userData.user) return json({ error: "Invalid session" }, 401);
    const db = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: profile } = await db.from("profiles").select("role").eq("id", userData.user.id).maybeSingle();
    if (profile?.role !== "admin") return json({ error: "Admin access required" }, 403);

    const body = await req.json();
    const action = String(body.action || "");
    if (!["create_shipment", "refresh_tracking", "request_pickup"].includes(action)) return json({ error: "Unsupported action" }, 400);
    if (!Deno.env.get("SHIPROCKET_API_EMAIL") || !Deno.env.get("SHIPROCKET_API_PASSWORD")) {
      return json({ connected: false, code: "SHIPROCKET_NOT_CONFIGURED", error: "Shiprocket credentials are not configured yet. Add them later in Supabase Secrets." }, 409);
    }
    const bearer = await getToken();
    const call = async (path: string, method = "GET", payload?: unknown) => {
      const response = await fetch(base + path, {
        method, headers: { "Content-Type": "application/json", Authorization: "Bearer " + bearer },
        ...(payload ? { body: JSON.stringify(payload) } : {}),
      });
      const data = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(data.message || JSON.stringify(data.errors || data) || "Shiprocket request failed");
      return data;
    };

    const orderId = String(body.order_id || "");
    if (!orderId) return json({ error: "order_id is required" }, 400);
    const { data: shipment } = await db.from("shiprocket_shipments").select("*").eq("order_id", orderId).maybeSingle();

    if (action === "create_shipment") {
      if (shipment?.shipment_id) return json({ connected: true, already_created: true, shipment });
      const { data: order, error: orderError } = await db.from("orders")
        .select("id,customer_id,subtotal,delivery_address,payment_method,created_at")
        .eq("id", orderId).maybeSingle();
      if (orderError || !order) return json({ error: "Order not found" }, 404);
      const address = order.delivery_address || {};
      const required = ["name", "phone", "address", "state", "pincode"];
      const missing = required.filter((key) => !String(address[key] || "").trim());
      if (!String(address.city || address.district || "").trim()) missing.push("city/district");
      if (missing.length) return json({ error: "Delivery address missing: " + missing.join(", ") }, 422);
      const { data: customer } = await db.from("profiles").select("full_name,phone").eq("id", order.customer_id).maybeSingle();
      const { data: items, error: itemsError } = await db.from("order_items")
        .select("quantity,unit_price,products(name,id)").eq("order_id", orderId);
      if (itemsError || !items?.length) return json({ error: "Order has no shippable products" }, 422);
      const pickup = Deno.env.get("SHIPROCKET_PICKUP_LOCATION");
      if (!pickup) return json({ error: "Add SHIPROCKET_PICKUP_LOCATION in Supabase Secrets." }, 409);
      const reference = "WF" + orderId.replaceAll("-", "").slice(0, 18);
      const customerName = String(address.name || customer?.full_name || "WORKLY FARM Customer").trim();
      const nameParts = customerName.split(/\s+/);
      const orderDate = new Date(order.created_at).toISOString().slice(0, 16).replace("T", " ");
      const orderItems = items.map((item: any, index: number) => ({
        name: item.products?.name || ("Farm product " + (index + 1)),
        sku: String(item.products?.id || ("WF-" + (index + 1))),
        units: Math.max(1, Math.ceil(Number(item.quantity || 1))),
        selling_price: Number(item.unit_price), discount: "0",
      }));
      const payload = {
        order_id: reference, order_date: orderDate, pickup_location: pickup,
        billing_customer_name: customerName, billing_last_name: nameParts.slice(1).join(" ") || "-",
        billing_address: String(address.address), billing_address_2: String(address.address2 || ""),
        billing_city: String(address.city || address.district), billing_state: String(address.state),
        billing_country: "India", billing_pincode: String(address.pincode),
        billing_email: String(address.email || userData.user.email || ""),
        billing_phone: String(address.phone || customer?.phone || ""),
        shipping_is_billing: true, order_items: orderItems,
        payment_method: order.payment_method === "cod" ? "COD" : "Prepaid",
        sub_total: Number(order.subtotal),
        length: Number(Deno.env.get("SHIPROCKET_PACKAGE_LENGTH_CM") || "10"),
        breadth: Number(Deno.env.get("SHIPROCKET_PACKAGE_BREADTH_CM") || "10"),
        height: Number(Deno.env.get("SHIPROCKET_PACKAGE_HEIGHT_CM") || "10"),
        weight: Number(Deno.env.get("SHIPROCKET_PACKAGE_WEIGHT_KG") || "0.5"),
      };
      const created = await call("/orders/create/adhoc", "POST", payload);
      const shipId = created.shipment_id;
      if (!shipId) throw new Error("Shiprocket did not return a shipment_id");
      const awbResult = await call("/courier/assign/awb", "POST", { shipment_id: shipId });
      const awb = awbResult.response?.data?.awb_code || awbResult.awb_code || null;
      const courier = awbResult.response?.data?.courier_name || awbResult.courier_name || null;
      const tracking = awb ? await call("/courier/track/awb/" + encodeURIComponent(String(awb))) : {};
      const trackingUrl = tracking.tracking_data?.track_url || tracking.tracking_url || null;
      const row = {
        order_id: orderId, shiprocket_order_id: String(created.order_id || ""),
        shipment_id: String(shipId), awb_code: awb ? String(awb) : null,
        courier_name: courier, tracking_url: trackingUrl,
        current_status: awb ? "AWB ASSIGNED" : "SHIPMENT CREATED",
        raw_tracking: { create: created, awb: awbResult, tracking },
        updated_at: new Date().toISOString(),
      };
      const { data: saved, error: saveError } = await db.from("shiprocket_shipments")
        .upsert(row, { onConflict: "order_id" }).select().single();
      if (saveError) throw saveError;
      return json({ connected: true, shipment: saved });
    }

    if (!shipment?.shipment_id) return json({ error: "Shiprocket shipment has not been created" }, 404);
    if (action === "request_pickup") {
      const result = await call("/courier/generate/pickup", "POST", { shipment_id: [Number(shipment.shipment_id)] });
      return json({ connected: true, result });
    }
    if (!shipment.awb_code) return json({ error: "AWB is not assigned yet" }, 409);
    const result = await call("/courier/track/awb/" + encodeURIComponent(shipment.awb_code));
    const trackingData = result.tracking_data || {};
    const status = trackingData.shipment_status || trackingData.current_status || shipment.current_status;
    const { data: updated, error } = await db.from("shiprocket_shipments").update({
      current_status: String(status),
      current_status_id: trackingData.shipment_status_id || trackingData.current_status_id || null,
      etd: trackingData.etd || null, tracking_url: trackingData.track_url || shipment.tracking_url,
      raw_tracking: result, updated_at: new Date().toISOString(),
    }).eq("id", shipment.id).select().single();
    if (error) throw error;
    return json({ connected: true, shipment: updated, tracking: result });
  } catch (error) {
    console.error("shiprocket-api:", error);
    return json({ error: error instanceof Error ? error.message : "Shiprocket request failed" }, 500);
  }
});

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

async function shiprocketToken() {
  const email = Deno.env.get("SHIPROCKET_API_EMAIL");
  const password = Deno.env.get("SHIPROCKET_API_PASSWORD");
  if (!email || !password) throw new Error("Shiprocket API credentials are missing from Supabase Edge Function Secrets.");
  const response = await fetch(base + "/auth/login", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ email, password }),
  });
  const payload = await response.json().catch(() => ({}));
  if (!response.ok || !payload.token) throw new Error(payload.message || "Shiprocket authentication failed.");
  return payload.token as string;
}

function rowsFrom(payload: any): any[] {
  if (Array.isArray(payload?.data)) return payload.data;
  if (Array.isArray(payload?.data?.data)) return payload.data.data;
  if (Array.isArray(payload?.orders)) return payload.orders;
  if (Array.isArray(payload?.inventory)) return payload.inventory;
  return [];
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  try {
    const url = Deno.env.get("SUPABASE_URL");
    const anon = Deno.env.get("SUPABASE_ANON_KEY");
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !anon || !service) throw new Error("Supabase function configuration is incomplete.");
    const authorization = req.headers.get("Authorization");
    if (!authorization) return json({ error: "Admin sign-in required." }, 401);
    const caller = createClient(url, anon, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await caller.auth.getUser();
    if (authError || !authData.user) return json({ error: "Invalid session." }, 401);
    const adminDb = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: profile, error: profileError } = await adminDb.from("profiles").select("role").eq("id", authData.user.id).maybeSingle();
    if (profileError || profile?.role !== "admin") return json({ error: "Administrator access required." }, 403);

    const token = await shiprocketToken();
    const call = async (path: string) => {
      const response = await fetch(base + path, { headers: { Authorization: "Bearer " + token } });
      const payload = await response.json().catch(() => ({}));
      if (!response.ok || payload?.success === false) {
        throw new Error(payload?.message || payload?.error || "Shiprocket SRF request failed (" + response.status + ").");
      }
      return payload;
    };

    // Read-only endpoints. This action never creates shipments, moves stock or debits wallets.
    const [ordersPayload, inventoryPayload] = await Promise.all([
      call("/orders?fbs_all_orders=1&shipping_method=fbs&per_page=100&page=1"),
      call("/inventory?per_page=100&page=1"),
    ]);
    const orders = rowsFrom(ordersPayload);
    const inventory = rowsFrom(inventoryPayload);
    const safeOrders = orders.slice(0, 100).map((order: any) => ({
      shiprocket_order_id: order.id ?? order.order_id ?? null,
      channel_order_id: order.channel_order_id ?? order.channel_orderId ?? null,
      fulfillment_status: order.fulfillment_status ?? order.status ?? "Not Provided",
      status: order.status ?? order.master_status ?? "Not Provided",
      shipment_id: order.shipment_id ?? order.awb_data?.shipment_id ?? null,
      warehouse_code: order.warehouse_code ?? order.warehouse?.code ?? null,
      order_date: order.created_at ?? order.order_date ?? null,
    }));
    const safeInventory = inventory.slice(0, 100).map((item: any) => ({
      sku: item.sku ?? null,
      name: item.name ?? "Unnamed Inventory Item",
      available_quantity: Number(item.available_quantity ?? 0),
      blocked_quantity: Number(item.blocked_quantity ?? 0),
      total_quantity: Number(item.total_quantity ?? 0),
      updated_on: item.updated_on ?? null,
    }));
    return json({
      connected: true,
      mode: "read_only",
      synced_at: new Date().toISOString(),
      orders_endpoint: "success",
      inventory_endpoint: "success",
      srf_order_rows_first_page: orders.length,
      inventory_rows_first_page: inventory.length,
      orders: safeOrders,
      inventory: safeInventory,
      pagination: {
        orders: ordersPayload?.meta?.pagination ?? ordersPayload?.meta ?? null,
        inventory: inventoryPayload?.meta?.pagination ?? inventoryPayload?.meta ?? null,
      },
      notice: "Read-only SRF check completed. No order was booked, no inventory was changed and no seller wallet was debited.",
    });
  } catch (error) {
    console.error("shiprocket-srf-sync", error);
    return json({ connected: false, error: error instanceof Error ? error.message : "SRF connection check failed." }, 400);
  }
});

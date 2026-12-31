import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const authorization = req.headers.get("Authorization");
    if (!authorization) return json({ error: "Sign in required" }, 401);
    const caller = createClient(url, anon, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false },
    });
    const { data: authData, error: authError } = await caller.auth.getUser();
    if (authError || !authData.user) return json({ error: "Invalid session" }, 401);
    const db = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: limitRows, error: limitError } = await db.rpc("consume_api_rate_limit", { p_subject_id: authData.user.id, p_scope: "seller-order-contacts", p_limit: 20, p_window_seconds: 60 });
    if (limitError) { console.error("contact rate limit check failed", limitError); return json({ error: "Contact protection temporarily unavailable. Please retry shortly." }, 503); }
    const limitRow = Array.isArray(limitRows) ? limitRows[0] : limitRows;
    if (!limitRow?.allowed) return new Response(JSON.stringify({ error: "Too many contact requests. Please wait before trying again.", retry_after_seconds: limitRow?.retry_after_seconds ?? 60 }), { status: 429, headers: { ...cors, "Content-Type": "application/json", "Retry-After": String(limitRow?.retry_after_seconds ?? 60) } });
    const { data: profile } = await db.from("profiles").select("role").eq("id", authData.user.id).maybeSingle();
    const isAdmin = profile?.role === "admin";
    const { order_ids } = await req.json();
    if (!Array.isArray(order_ids) || order_ids.length < 1 || order_ids.length > 100) {
      return json({ error: "Provide between 1 and 100 order IDs." }, 400);
    }
    const ids = [...new Set(order_ids.map((v: unknown) => String(v)))];
    if (!isAdmin) {
      if (profile?.role !== "seller") return json({ error: "Seller access required." }, 403);
      const { data: seller } = await db.from("seller_profiles").select("id").eq("user_id", authData.user.id).maybeSingle();
      if (!seller?.id) return json({ error: "Seller profile not found." }, 403);
      const { data: ownedItems, error: ownershipError } = await db.from("order_items")
        .select("order_id").eq("seller_id", seller.id).in("order_id", ids);
      if (ownershipError) throw ownershipError;
      const allowed = new Set((ownedItems || []).map((x: any) => String(x.order_id)));
      const requested = ids.filter((id: string) => allowed.has(id));
      const contacts = [];
      for (const orderId of requested) {
        const { data: order } = await db.from("orders").select("customer_id").eq("id", orderId).maybeSingle();
        if (!order?.customer_id) continue;
        const { data: authUser } = await db.auth.admin.getUserById(order.customer_id);
        if (authUser?.user?.email) contacts.push({ order_id: orderId, email: authUser.user.email });
      }
      return json({ contacts });
    }
    const { data: orders, error: ordersError } = await db.from("orders").select("id,customer_id").in("id", ids);
    if (ordersError) throw ordersError;
    const contacts = [];
    for (const order of orders || []) {
      const { data: authUser } = await db.auth.admin.getUserById(order.customer_id);
      if (authUser?.user?.email) contacts.push({ order_id: String(order.id), email: authUser.user.email });
    }
    return json({ contacts });
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : String(error) }, 500);
  }
});
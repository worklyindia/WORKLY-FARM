import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { ipToSubjectId, isUuid } from "../_shared/request-idempotency.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200, retryAfter?: number) =>
  new Response(JSON.stringify(body), {
    status,
    headers: {
      ...cors,
      "Content-Type": "application/json",
      ...(retryAfter ? { "Retry-After": String(retryAfter) } : {}),
    },
  });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    const url = Deno.env.get("SUPABASE_URL");
    const anon = Deno.env.get("SUPABASE_ANON_KEY");
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !anon || !service) return json({ error: "Order service is not configured" }, 503);

    const authorization = req.headers.get("Authorization") ?? "";
    const token = authorization.replace(/^Bearer\s+/i, "");
    if (!token || token === authorization) return json({ error: "Authentication required" }, 401);

    const caller = createClient(url, anon, {
      global: { headers: { Authorization: `Bearer ${token}` } },
      auth: { persistSession: false },
    });
    const { data: authData, error: authError } = await caller.auth.getUser(token);
    if (authError || !authData.user) return json({ error: "Invalid session" }, 401);

    let body: Record<string, unknown>;
    try {
      const parsed = await req.json();
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
        return json({ error: "Invalid order request" }, 400);
      }
      body = parsed as Record<string, unknown>;
    } catch {
      return json({ error: "Invalid JSON" }, 400);
    }

    const idempotencyKey = body.idempotency_key;
    if (!isUuid(idempotencyKey)) return json({ error: "A valid idempotency key is required" }, 422);

    const admin = createClient(url, service, { auth: { persistSession: false } });
    if (body.action === "replay") {
      const { data, error } = await admin.rpc("get_order_creation_result", {
        p_user_id: authData.user.id,
        p_idempotency_key: idempotencyKey,
      });
      if (error) return json({ error: "Could not recover the previous order result" }, 503);
      if (!data) return json({ found: false });
      const status = Number(data.status ?? 500);
      const savedBody = data.body && typeof data.body === "object" ? data.body : { error: "Saved order response is invalid" };
      if (status === 200) return json({ found: true, ...savedBody });
      const retry = Number((savedBody as Record<string, unknown>).retry_after_seconds ?? 0);
      return json(savedBody, status, retry > 0 ? retry : undefined);
    }

    const deliveryAddress = body.delivery_address;
    const deliveryQuote = body.delivery_quote;
    const paymentMethod = body.payment_method;
    if (!deliveryAddress || typeof deliveryAddress !== "object" || Array.isArray(deliveryAddress) ||
        !deliveryQuote || typeof deliveryQuote !== "object" || Array.isArray(deliveryQuote) ||
        !["cod", "razorpay"].includes(String(paymentMethod))) {
      return json({ error: "Delivery address, payment method, and verified delivery quote are required" }, 422);
    }

    const rawIp = req.headers.get("cf-connecting-ip") ??
      req.headers.get("x-real-ip") ??
      req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ??
      "";
    const ipSubjectId = rawIp ? await ipToSubjectId(rawIp) : null;

    const { data, error } = await admin.rpc("place_order_from_cart_with_delivery", {
      p_user_id: authData.user.id,
      p_delivery_address: deliveryAddress,
      p_payment_method: paymentMethod,
      p_delivery_quote: deliveryQuote,
      p_idempotency_key: idempotencyKey,
      p_ip_subject_id: ipSubjectId,
    });
    if (error) {
      const message = error.message || "Order could not be created";
      return json({ error: message }, 409);
    }
    if (!data || typeof data !== "object") return json({ error: "Order service returned an invalid response" }, 502);

    const status = Number(data.status ?? 500);
    const resultBody = data.body && typeof data.body === "object" ? data.body : { error: "Order response is invalid" };
    const retry = Number((resultBody as Record<string, unknown>).retry_after_seconds ?? 0);
    return json(resultBody, status, status === 429 && retry > 0 ? retry : undefined);
  } catch (error) {
    console.error("place-order request failed", error instanceof Error ? error.message : "unknown error");
    return json({ error: "Order service temporarily unavailable. Retry with the same idempotency key." }, 503);
  }
});

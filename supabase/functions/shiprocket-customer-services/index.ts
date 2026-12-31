import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { ...cors, "Content-Type": "application/json" },
});
const base = "https://apiv2.shiprocket.in/v1/external";

async function shiprocketToken() {
  const email = Deno.env.get("SHIPROCKET_API_EMAIL");
  const password = Deno.env.get("SHIPROCKET_API_PASSWORD");
  if (!email || !password) throw new Error("Shiprocket API credentials are not configured.");
  const response = await fetch(base + "/auth/login", {
    method: "POST", headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ email, password }),
  });
  const data = await response.json().catch(() => ({}));
  if (!response.ok || !data.token) throw new Error(data.message || "Shiprocket authentication failed.");
  return String(data.token);
}
function clean(v: unknown) { return String(v ?? "").trim(); }
function validPhone(v: unknown) { return /^[6-9][0-9]{9}$/.test(clean(v).replace(/\D/g, "")); }
function validPin(v: unknown) { return /^[1-9][0-9]{5}$/.test(clean(v)); }
function splitName(v: string) {
  const p = v.trim().split(/\s+/);
  return { first: p[0] || "Customer", last: p.slice(1).join(" ") || "-" };
}
Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  try {
    const url = Deno.env.get("SUPABASE_URL")!, anon = Deno.env.get("SUPABASE_ANON_KEY")!;
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const authorization = req.headers.get("Authorization");
    if (!authorization) return json({ error: "Sign in required" }, 401);
    const caller = createClient(url, anon, { global: { headers: { Authorization: authorization } }, auth: { persistSession: false } });
    const { data: auth, error: authError } = await caller.auth.getUser();
    if (authError || !auth.user) return json({ error: "Invalid session" }, 401);
    const db = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });
    const {data:limitRows,error:limitError}=await db.rpc("consume_api_rate_limit",{p_subject_id:auth.user.id,p_scope:"shiprocket-customer-services",p_limit:12,p_window_seconds:60});
    if(limitError){console.error("rate limit check failed",limitError);return json({error:"Request protection temporarily unavailable. Please retry shortly."},503);}
    const limitRow=Array.isArray(limitRows)?limitRows[0]:limitRows;
    if(!limitRow?.allowed)return new Response(JSON.stringify({error:"Too many requests. Please wait before trying again.",retry_after_seconds:limitRow?.retry_after_seconds??60}),{status:429,headers:{...cors,"Content-Type":"application/json","Retry-After":String(limitRow?.retry_after_seconds??60)}});
    const body = await req.json();
    const action = clean(body.action);
    const token = await shiprocketToken();
    const sr = async (path: string, method = "GET", payload?: unknown) => {
      const response = await fetch(base + path, {
        method, headers: { Authorization: "Bearer " + token, "Content-Type": "application/json" },
        ...(payload === undefined ? {} : { body: JSON.stringify(payload) }),
      });
      const data = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(data.message || JSON.stringify(data.errors || data) || "Shiprocket request failed.");
      return data;
    };

    if (action === "validate_address") {
      const pin = clean(body.delivery_pincode);
      const payment = clean(body.payment_method || "prepaid").toLowerCase();
      if (!validPin(pin)) return json({ valid: false, code: "INVALID_PIN", error: "Enter a valid 6-digit Indian PIN code." }, 422);
      if (!["cod", "prepaid", "razorpay"].includes(payment)) return json({ valid: false, error: "Unsupported payment method." }, 422);
      const { data: cart, error: cartError } = await db.from("cart_items")
        .select("quantity,products(id,price,shipping_weight_kg,shipping_length_cm,shipping_breadth_cm,shipping_height_cm,seller_id)")
        .eq("user_id", auth.user.id);
      if (cartError) throw cartError;
      if (!cart?.length) return json({ valid: false, error: "Your cart is empty." }, 422);
      const groups = new Map<string, any[]>();
      for (const row of cart) {
        const product = row.products;
        if (!product?.seller_id) throw new Error("A cart product has no seller.");
        groups.set(product.seller_id, [...(groups.get(product.seller_id) || []), row]);
      }
      const { data: sellers, error: sellerError } = await db.from("seller_profiles")
        .select("id,store_name,pickup_pincode").in("id", [...groups.keys()]);
      if (sellerError) throw sellerError;
      const checks = [];
      for (const [sellerId, rows] of groups) {
        const seller = sellers?.find((s: any) => s.id === sellerId);
        const pickup = clean(seller?.pickup_pincode);
        if (!validPin(pickup)) {
          checks.push({ seller_id: sellerId, serviceable: false, reason: "Seller pickup PIN code is missing or invalid." });
          continue;
        }
        const dimensions = rows.map((r: any) => ({
          q: Number(r.quantity), w: Number(r.products?.shipping_weight_kg),
          l: Number(r.products?.shipping_length_cm), b: Number(r.products?.shipping_breadth_cm),
          h: Number(r.products?.shipping_height_cm),
        }));
        if (dimensions.some((x: any) => ![x.q,x.w,x.l,x.b,x.h].every(Number.isFinite) || x.q <= 0 || x.w <= 0 || x.l <= 0 || x.b <= 0 || x.h <= 0)) {
          checks.push({ seller_id: sellerId, serviceable: false, reason: "Product package weight or dimensions are incomplete." });
          continue;
        }
        const weight = Number(dimensions.reduce((sum: number, x: any) => sum + x.q * x.w, 0).toFixed(3));
        const qs = new URLSearchParams({
          pickup_postcode: pickup, delivery_postcode: pin, weight: String(weight),
          cod: payment === "cod" ? "1" : "0",
          declared_value: String(rows.reduce((sum: number, r: any) => sum + Number(r.products.price) * Number(r.quantity), 0)),
          length: String(Math.max(...dimensions.map((x: any) => x.l))),
          breadth: String(Math.max(...dimensions.map((x: any) => x.b))),
          height: String(Math.max(...dimensions.map((x: any) => x.h))),
        });
        const data = await sr("/courier/serviceability/?" + qs.toString());
        const options = data.data?.available_courier_companies || data.available_courier_companies || [];
        checks.push({
          seller_id: sellerId, store_name: seller?.store_name || "Seller",
          serviceable: options.length > 0,
          courier_count: options.length,
          lowest_rate: options.length ? Math.min(...options.map((x: any) => Number(x.rate ?? x.freight_charge ?? Infinity)).filter(Number.isFinite)) : null,
          estimated_delivery: options[0]?.etd || null,
          message: options.length ? "PIN code route is serviceable. This does not verify the exact street address." : "No courier currently serves this pickup-to-delivery PIN route.",
        });
      }
      return json({ valid: checks.every((x: any) => x.serviceable), address_format_valid: true, delivery_pincode: pin, checks });
    }

    if (action === "create_reverse_pickup") {
      const orderId = clean(body.order_id), sellerId = clean(body.seller_id);
      const reason = clean(body.return_reason);
      if (!orderId || !sellerId || !reason) return json({ error: "order_id, seller_id and return_reason are required." }, 422);
      const allowedReasons = [
        "Bought by Mistake","Better price available","Performance or quality not adequate","Incompatible or not useful",
        "Product damaged, but shipping box OK","Item arrived too late","Missing parts or accessories",
        "Both product and shipping box damaged","Wrong item was sent","Item defective or doesn't work",
        "No longer needed","Didn't approve purchase","Inaccurate website description","Return against replacement",
        "Delay Refund","Delivered Late","Product does not Match Description on Website",
        "Both Product & Outer Box Damaged","Defective or does not work","Product damaged, but outer Box OK",
        "Missing Parts or Accessories","Incorrect Item Delivered","Product Defective or Doesn't Work",
        "Product performance/quality is not up to my expectations","Other","Changed my mind","Does not fit",
        "Size not as expected","Item is damaged","Received wrong item","Parcel damaged on arrival",
        "Quality not as expected","Missing Item or accessories","Performance not adequate","Not as described",
        "Arrived too late","Order Not Received","Empty Package","Wrong item or Wrong colour was sent",
        "Item defective, expired, spoilt or does not work","Items or parts missing","Size or Quantity issues",
        "Status as delivered but order not received","N/A",
      ];
      const chosenReason = allowedReasons.find(x => x.toLowerCase() === reason.toLowerCase());
      if (!chosenReason) return json({ error: "Select a valid Shiprocket return reason." }, 422);
      const { data: order, error: orderError } = await db.from("orders")
        .select("id,customer_id,status,subtotal,delivery_fee,delivery_address,payment_method,created_at")
        .eq("id", orderId).eq("customer_id", auth.user.id).maybeSingle();
      if (orderError) throw orderError;
      if (!order) return json({ error: "Order not found for this customer." }, 404);
      if (String(order.status).toLowerCase() !== "delivered") return json({ error: "Reverse pickup is available only after the order is delivered." }, 409);
      const { data: deliveredShipments, error: deliveredLookupError } = await db.from("shiprocket_shipments")
        .select("delivered_at").eq("order_id", orderId).not("delivered_at", "is", null)
        .order("delivered_at", { ascending: false }).limit(1);
      if (deliveredLookupError) throw deliveredLookupError;
      const deliveredAt = deliveredShipments?.[0]?.delivered_at ? Date.parse(String(deliveredShipments[0].delivered_at)) : NaN;
      if (!Number.isFinite(deliveredAt) || Date.now() > deliveredAt + 24 * 60 * 60 * 1000) {
        return json({ error: "The 24-hour return window has expired or delivery time is not verified." }, 409);
      }
      const sellerFaultReasons = new Set([
        "product damaged, but shipping box ok","both product and shipping box damaged",
        "wrong item was sent","item defective or doesn't work","missing parts or accessories",
        "inaccurate website description","item is damaged","received wrong item",
        "parcel damaged on arrival","missing item or accessories","not as described",
        "wrong item or wrong colour was sent","item defective, expired, spoilt or does not work",
        "items or parts missing","status as delivered but order not received",
        "product does not match description on website","defective or does not work",
        "product damaged, but outer box ok","incorrect item delivered",
        "product defective or doesn't work","product performance/quality is not up to my expectations",
        "performance or quality not adequate","delivered late","item arrived too late",
      ]);
      const inferredReturnType = sellerFaultReasons.has(chosenReason.toLowerCase()) ? "seller_fault" : "customer_changed_mind";
      const { data: priorReturn, error: priorReturnError } = await db.from("return_requests")
        .select("id,status,return_type").eq("order_id", orderId).eq("customer_id", auth.user.id).maybeSingle();
      if (priorReturnError) throw priorReturnError;
      if (priorReturn?.status === "refunded") return json({ error: "This order has already been refunded." }, 409);
      const returnType = priorReturn?.return_type || inferredReturnType;
      const { data: sharedCost, error: sharedCostError } = await db.from("shared_delivery_cost_settings")
        .select("customer_percent,seller_percent,workly_mart_percent,is_enabled").eq("id",1).single();
      const { data: refundSettings, error: refundSettingsError } = await db.from("refund_product_settings")
        .select("is_enabled,refund_original_delivery_on_seller_fault,refund_original_delivery_on_customer_change_mind").eq("id",1).single();
      if (sharedCostError || !sharedCost?.is_enabled || refundSettingsError || !refundSettings?.is_enabled) {
        return json({ error: "Admin Refund / Shared Cost Settings Are Unavailable." }, 503);
      }
      if (Math.abs(Number(sharedCost.customer_percent)+Number(sharedCost.seller_percent)+Number(sharedCost.workly_mart_percent)-100)>0.001) {
        return json({ error: "Admin Shared Cost Percentages Must Total Exactly 100%." }, 503);
      }
      const { data: priorReverseRows, error: priorReverseError } = await db.from("shiprocket_return_shipments")
        .select("seller_id,reverse_charge").eq("order_id",orderId).not("reverse_charge","is",null);
      if (priorReverseError) throw priorReverseError;
      const existingReverseCharge = (priorReverseRows || [])
        .filter((x:any)=>x.seller_id!==sellerId)
        .reduce((sum:number,x:any)=>sum+Math.max(0,Number(x.reverse_charge)||0),0);
      const refundOriginalDelivery = returnType === "seller_fault"
        ? refundSettings.refund_original_delivery_on_seller_fault === true
        : refundSettings.refund_original_delivery_on_customer_change_mind === true;
      const refundPreview = {
        product_amount: Number(order.subtotal || 0),
        original_delivery_fee: Number(order.delivery_fee || 0),
        existing_reverse_charge: Number(existingReverseCharge.toFixed(2)),
        customer_percent: Number(sharedCost.customer_percent),
        seller_percent: Number(sharedCost.seller_percent),
        workly_mart_percent: Number(sharedCost.workly_mart_percent),
        refund_original_delivery: refundOriginalDelivery,
        return_type: returnType,
      };
      const { data: existing, error: existingError } = await db.from("shiprocket_returns")
        .select("*").eq("order_id", orderId).eq("seller_id", sellerId).maybeSingle();
      if (existingError) throw existingError;
      if (existing?.shipment_id || existing?.shiprocket_order_id) return json({ return: existing, already_created: true });
      const { data: seller, error: sellerError } = await db.from("seller_profiles")
        .select("id,store_name,owner_name,pickup_contact_name,pickup_phone,pickup_email,pickup_address_line1,pickup_address_line2,pickup_city,pickup_district,pickup_state,pickup_pincode,shiprocket_pickup_location_name")
        .eq("id", sellerId).maybeSingle();
      if (sellerError) throw sellerError;
      if (!seller) return json({ error: "Seller return address is unavailable." }, 422);
      const a = order.delivery_address || {};
      const customerName = clean(a.name || a.recipient_name);
      const customerPhone = clean(a.phone);
      const customerAddress = clean(a.address || a.address_line1);
      const customerCity = clean(a.city || a.district);
      const customerState = clean(a.state);
      const customerPin = clean(a.pincode);
      const customerEmail = clean(a.email || auth.user.email);
      const sellerAddress = clean(seller.pickup_address_line1);
      const sellerPhone = clean(seller.pickup_phone);
      const sellerPin = clean(seller.pickup_pincode);
      const sellerCity = clean(seller.pickup_city || seller.pickup_district);
      const sellerState = clean(seller.pickup_state);
      const sellerName = clean(seller.pickup_contact_name || seller.owner_name || seller.store_name);
      const sellerEmail = clean(seller.pickup_email);
      if (!customerName || !validPhone(customerPhone) || customerAddress.length < 3 || !customerCity || !customerState || !validPin(customerPin) || !customerEmail) {
        return json({ error: "Customer return pickup address needs a valid name, mobile, full address, city, state, PIN code and email." }, 422);
      }
      if (!sellerName || !validPhone(sellerPhone) || sellerAddress.length < 3 || !sellerCity || !sellerState || !validPin(sellerPin) || !sellerEmail) {
        return json({ error: "Seller return destination address is incomplete. Ask the seller to update pickup details." }, 422);
      }
      const { data: items, error: itemError } = await db.from("order_items")
        .select("quantity,unit_price,product_id,seller_id,products(id,name,shipping_weight_kg,shipping_length_cm,shipping_breadth_cm,shipping_height_cm)")
        .eq("order_id", orderId).eq("seller_id", sellerId);
      if (itemError) throw itemError;
      if (!items?.length) return json({ error: "No order items found for this seller." }, 422);
      const dims = items.map((x: any) => ({
        q: Number(x.quantity), w: Number(x.products?.shipping_weight_kg),
        l: Number(x.products?.shipping_length_cm), b: Number(x.products?.shipping_breadth_cm),
        h: Number(x.products?.shipping_height_cm),
      }));
      if (dims.some((x: any) => ![x.q,x.w,x.l,x.b,x.h].every(Number.isFinite) || x.q <= 0 || x.w <= 0 || x.l <= 0 || x.b <= 0 || x.h <= 0)) {
        return json({ error: "Return parcel weight and dimensions are missing. Seller must complete product shipping details." }, 422);
      }
      const weight = Number(dims.reduce((s: number,x: any)=>s+x.q*x.w,0).toFixed(3));
      const length = Math.max(...dims.map((x: any)=>x.l)), breadth = Math.max(...dims.map((x: any)=>x.b)), height = Math.max(...dims.map((x: any)=>x.h));
      const returnRatesQuery = new URLSearchParams({
        pickup_postcode: customerPin, delivery_postcode: sellerPin, weight: String(weight),
        cod: "0", is_return: "1", declared_value: String(items.reduce((sum: number,x: any)=>sum+Number(x.unit_price)*Number(x.quantity),0)),
        length: String(length), breadth: String(breadth), height: String(height),
      });
      const rateData = await sr("/courier/serviceability/?" + returnRatesQuery.toString());
      const rateOptions = rateData.data?.available_courier_companies || rateData.available_courier_companies || [];
      const selectedCourierId = clean(body.courier_company_id);
      const options = rateOptions.map((x: any) => ({
        courier_company_id: String(x.courier_company_id || x.id || ""),
        courier_name: clean(x.courier_name),
        rate: Number(x.rate ?? x.freight_charge ?? NaN),
        estimated_delivery: x.etd || null,
      })).filter((x: any) => x.courier_company_id && Number.isFinite(x.rate) && x.rate >= 0);
      if (!options.length) return json({ error: "No reverse-pickup courier is serviceable for this PIN-code route." }, 422);
      if (!selectedCourierId) return json({ quote_required: true, return_type: returnType, refund_preview: refundPreview, return_couriers: options, message: "Select a courier and confirm its displayed return charge before booking pickup." });
      const selected = options.find((x: any) => x.courier_company_id === selectedCourierId);
      const confirmedRate = Number(body.confirmed_return_rate);
      if (!selected || !Number.isFinite(confirmedRate) || Number(confirmedRate.toFixed(2)) !== Number(selected.rate.toFixed(2))) {
        return json({ error: "Return courier quote changed or charge confirmation is missing. Refresh the quote and confirm the exact amount.", return_couriers: options }, 409);
      }
      // Create or reuse the order-level return record so the final reverse-delivery
      // webhook can trigger the Razorpay refund automatically.
      let returnRequestId = priorReturn?.id ?? null;
      if (!priorReturn) {
        const { data: insertedReturn, error: returnInsertError } = await db.from("return_requests").insert({
          order_id: orderId, customer_id: auth.user.id, reason: chosenReason,
          description: "Reverse pickup booked through Delivery service.", return_type: returnType, status: "approved",
        }).select("id").single();
        if (returnInsertError) throw returnInsertError;
        returnRequestId = insertedReturn.id;
      }
      const ref = ("WFR" + orderId.replace(/-/g,"").slice(0,20) + sellerId.replace(/-/g,"").slice(0,8)).slice(0,48);
      const { error: insertError } = await db.from("shiprocket_returns").insert({
        order_id: orderId, seller_id: sellerId, customer_id: auth.user.id,
        return_reference: ref, return_reason: chosenReason, status: "creating",
      });
      if (insertError && !String(insertError.message).toLowerCase().includes("duplicate")) throw insertError;
      const names = splitName(customerName), sellerNames = splitName(sellerName);
      const returnPayload = {
        order_id: ref, order_date: new Date().toISOString().slice(0,10),
        pickup_customer_name: names.first, pickup_last_name: names.last,
        pickup_address: customerAddress, pickup_address_2: clean(a.address2 || a.landmark),
        pickup_city: customerCity, pickup_state: customerState, pickup_country: "India",
        pickup_pincode: customerPin, pickup_email: customerEmail, pickup_phone: customerPhone,
        shipping_customer_name: sellerNames.first, shipping_last_name: sellerNames.last,
        shipping_address: sellerAddress, shipping_address_2: clean(seller.pickup_address_line2),
        shipping_city: sellerCity, shipping_state: sellerState, shipping_country: "India",
        shipping_pincode: sellerPin, shipping_email: sellerEmail, shipping_phone: sellerPhone,
        payment_method: "Prepaid", return_reason: chosenReason,
        order_items: items.map((x: any) => ({
          name: clean(x.products?.name) || "Returned Product", sku: clean(x.product_id),
          units: Math.max(1, Math.ceil(Number(x.quantity))), selling_price: Number(x.unit_price), discount: 0,
        })),
        sub_total: Number(items.reduce((s: number,x: any)=>s+Number(x.unit_price)*Number(x.quantity),0).toFixed(2)),
        weight, length, breadth, height,
      };
      const created = await sr("/orders/create/return", "POST", returnPayload);
      const data = created.data || created;
      const shipmentId = data.shipment_id || data.shipment?.id;
      if (!shipmentId) throw new Error(data.message || "Shiprocket did not return a reverse shipment ID.");
      let awb = clean(data.awb_code);
      let courierName = clean(data.courier_name);
      let awbResult: any = null;
      if (!awb) {
        awbResult = await sr("/courier/assign/awb", "POST", { shipment_id: Number(shipmentId), courier_id: Number(selectedCourierId) });
        const assigned = awbResult.response?.data || awbResult.data || awbResult;
        awb = clean(assigned.awb_code);
        courierName = clean(assigned.courier_name || courierName);
      }
      let pickupResult: any = null;
      if (awb) pickupResult = await sr("/courier/generate/pickup", "POST", { shipment_id: [Number(shipmentId)] });
      const { data: saved, error: saveError } = await db.from("shiprocket_returns").update({
        shiprocket_order_id: clean(data.order_id), shipment_id: String(shipmentId),
        awb_code: awb || null, courier_name: courierName || null,
        tracking_url: clean(data.tracking_url) || null, label_url: clean(data.label_url) || null,
        status: awb ? "pickup_requested" : "awb_pending",
        raw_response: { create: created, assign_awb: awbResult, pickup: pickupResult },
        updated_at: new Date().toISOString(),
      }).eq("return_reference", ref).select().single();
      if (saveError) throw saveError;
      if (returnRequestId) {
        const { error: ledgerShipmentError } = await db.from("shiprocket_return_shipments").upsert({
          return_request_id: returnRequestId, order_id: orderId, seller_id: sellerId,
          shiprocket_order_id: clean(data.order_id), shipment_id: String(shipmentId),
          awb_code: awb || null, current_status: "pickup_requested",
          reverse_charge: Number(selected.rate.toFixed(2)),
          charge_source: "shiprocket_serviceability_booking_quote",
          raw_payload: { quote: selected, create: created, assign_awb: awbResult, pickup: pickupResult },
          updated_at: new Date().toISOString(),
        }, { onConflict: "return_request_id,seller_id" });
        if (ledgerShipmentError) throw ledgerShipmentError;
      }
      return json({ created: true, return: saved });
    }

    return json({ error: "Unsupported action. Use validate_address or create_reverse_pickup." }, 400);
  } catch (error) {
    console.error("shiprocket-customer-services", error);
    return json({ error: error instanceof Error ? error.message : "Shiprocket service failed." }, 500);
  }
});

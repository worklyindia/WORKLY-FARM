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

function etaHours(option: any): number {
  const rawHours = option?.etd_hours;
  const hours = rawHours === null || rawHours === undefined || rawHours === "" ? Number.NaN : Number(rawHours);
  if (Number.isFinite(hours) && hours >= 0) return hours;
  const etd = String(option?.etd ?? option?.estimated_delivery_days ?? "").trim().toLowerCase();
  if (!etd) return Number.POSITIVE_INFINITY;
  if (/\btoday\b|\bsame day\b/.test(etd)) return 0;
  if (/\btomorrow\b/.test(etd)) return 24;
  const match = etd.match(/(\d+(?:\.\d+)?)/);
  if (match) return Number(match[1]) * (/hour|hr/.test(etd) ? 1 : 24);
  const date = Date.parse(etd);
  if (Number.isFinite(date)) return Math.max(0, (date - Date.now()) / 3600000);
  return Number.POSITIVE_INFINITY;
}


async function getToken() {
  const email = Deno.env.get("SHIPROCKET_API_EMAIL");
  const password = Deno.env.get("SHIPROCKET_API_PASSWORD");
  if (!email || !password) throw new Error("Shiprocket API email/password secrets are missing.");
  const response = await fetch(base + "/auth/login", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ email, password }),
  });
  const data = await response.json();
  if (!response.ok || !data.token) throw new Error(data.message || "Shiprocket authentication failed.");
  return data.token as string;
}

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
    const { data: limitRows, error: limitError } = await db.rpc("consume_api_rate_limit", { p_subject_id: authData.user.id, p_scope: "shiprocket-api", p_limit: 20, p_window_seconds: 60 });
    if (limitError) { console.error("rate limit check failed", limitError); return json({ error: "Rate limit protection temporarily unavailable. Please retry shortly." }, 503); }
    const limitRow = Array.isArray(limitRows) ? limitRows[0] : limitRows;
    if (!limitRow?.allowed) return new Response(JSON.stringify({ error: "Too many delivery requests. Please wait before trying again.", retry_after_seconds: limitRow?.retry_after_seconds ?? 60 }), { status: 429, headers: { ...cors, "Content-Type": "application/json", "Retry-After": String(limitRow?.retry_after_seconds ?? 60) } });
    const { data: profile } = await db.from("profiles").select("role").eq("id", authData.user.id).maybeSingle();
    const isAdmin = profile?.role === "admin";
    const isSeller = profile?.role === "seller";
    const isCustomer = !isAdmin && !isSeller;
    const body = await req.json();
    const action = String(body.action || "");
    const orderId = String(body.order_id || "");
    const requestedSellerId = String(body.seller_id || "");
    let configuredCustomerPercent = 0, configuredSellerPercent = 0, configuredWorklyMartPercent = 0;
    if (action !== "cancel_order" && action !== "wallet_balance") {
      const { data: costSettings, error: costSettingsError } = await db.from("shared_delivery_cost_settings")
        .select("customer_percent,seller_percent,workly_mart_percent,is_enabled").eq("id", 1).single();
      if (costSettingsError || !costSettings) throw new Error("Shared delivery cost settings are unavailable.");
      configuredCustomerPercent = Number(costSettings.customer_percent);
      configuredSellerPercent = Number(costSettings.seller_percent);
      configuredWorklyMartPercent = Number(costSettings.workly_mart_percent);
      if (![configuredCustomerPercent, configuredSellerPercent, configuredWorklyMartPercent].every(Number.isFinite)
        || Math.abs(configuredCustomerPercent + configuredSellerPercent + configuredWorklyMartPercent - 100) > 0.001) {
        throw new Error("Shared delivery cost percentages must total exactly 100%.");
      }
    }
    if (!["create_shipment", "refresh_tracking", "request_pickup", "wallet_balance", "cancel_order"].includes(action) || (action !== "wallet_balance" && !orderId)) return json({ error: "Unsupported action or missing order_id" }, 400);
    if (action === "wallet_balance" && !isAdmin) return json({ error: "Admin access required" }, 403);
    if (isCustomer && !["create_shipment", "cancel_order"].includes(action)) return json({ error: "Customer access is limited to their own order delivery actions." }, 403);
    if (action === "cancel_order" && !isCustomer && !isAdmin) return json({ error: "Only the customer or an admin can cancel this order." }, 403);

    let authorizedSellerId = "";
    if (isSeller) {
      const { data: sellerProfile } = await db.from("seller_profiles").select("id").eq("user_id", authData.user.id).maybeSingle();
      authorizedSellerId = String(sellerProfile?.id || "");
      if (!authorizedSellerId || requestedSellerId !== authorizedSellerId) return json({ error: "You can only manage your own seller orders" }, 403);
      const { data: ownedItem } = await db.from("order_items").select("id").eq("order_id", orderId).eq("seller_id", authorizedSellerId).limit(1).maybeSingle();
      if (!ownedItem) return json({ error: "This order does not belong to your store" }, 403);
    }
    let token: string | null = null;
    const call = async (path: string, method = "GET", payload?: unknown) => {
      if (!token) token = await getToken();
      const response = await fetch(base + path, {
        method,
        headers: { "Content-Type": "application/json", Authorization: "Bearer " + token },
        ...(payload ? { body: JSON.stringify(payload) } : {}),
      });
      const data = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(data.message || JSON.stringify(data.errors || data) || "Shiprocket request failed.");
      return data;
    };

    const schedulePickup = async (shipment: any) => {
      if (shipment.pickup_status === "scheduled") return shipment;
      if (!shipment.shipment_id || !shipment.awb_code) return shipment;
      const now = new Date().toISOString();
      const previousRaw = shipment.raw_tracking && typeof shipment.raw_tracking === "object"
        ? shipment.raw_tracking : {};
      let pickup: any;
      try {
        pickup = await call("/courier/generate/pickup", "POST", {
          shipment_id: [Number(shipment.shipment_id)],
        });
        const pickupData = pickup?.data || pickup?.payload || pickup;
        if (pickupData?.status === 0 || pickupData?.status === false) {
          throw new Error(pickupData?.message || "Delivery partner did not confirm pickup scheduling.");
        }
      } catch (pickupError) {
        const message = pickupError instanceof Error ? pickupError.message : String(pickupError);
        const { data: failed } = await db.from("shiprocket_shipments").update({
          pickup_status: "failed",
          pickup_error: message,
          current_status: "AWB ASSIGNED - PICKUP PENDING",
          raw_tracking: { ...previousRaw, pickup_error: message },
          updated_at: new Date().toISOString(),
        }).eq("id", shipment.id).select().maybeSingle();
        return failed || { ...shipment, pickup_status: "failed", pickup_error: message };
      }

      const pickupData = pickup?.data || pickup?.payload || pickup;
      const requestId = pickupData?.pickup_id || pickupData?.pickup_request_id || pickupData?.id || null;
      const { data: scheduled, error: scheduleError } = await db.from("shiprocket_shipments").update({
        pickup_status: "scheduled",
        pickup_requested_at: now,
        pickup_request_id: requestId == null ? null : String(requestId),
        pickup_error: null,
        current_status: "PICKUP SCHEDULED",
        raw_tracking: { ...previousRaw, pickup_request: pickup },
        updated_at: now,
      }).eq("id", shipment.id).select().single();
      if (scheduleError) throw scheduleError;

      try {
        const manifest = await call("/manifests/generate", "POST", {
          shipment_id: [Number(shipment.shipment_id)],
        });
        const manifestUrl = manifest?.manifest_url || manifest?.data?.manifest_url || scheduled.manifest_url;
        const { data: withManifest } = await db.from("shiprocket_shipments").update({
          manifest_url: manifestUrl || null,
          raw_tracking: { ...(scheduled.raw_tracking || {}), manifest },
          updated_at: new Date().toISOString(),
        }).eq("id", shipment.id).select().maybeSingle();
        return withManifest || scheduled;
      } catch (manifestError) {
        const message = manifestError instanceof Error ? manifestError.message : String(manifestError);
        const { data: withManifestError } = await db.from("shiprocket_shipments").update({
          raw_tracking: { ...(scheduled.raw_tracking || {}), manifest_error: message },
          updated_at: new Date().toISOString(),
        }).eq("id", shipment.id).select().maybeSingle();
        return withManifestError || scheduled;
      }
    };

    if (action === "wallet_balance") {
      const wallet = await call("/account/details/wallet-balance");
      const amount = Number(wallet?.data?.balance_amount);
      if (!Number.isFinite(amount)) throw new Error("Shiprocket Wallet Balance Was Not Returned.");
      return json({ connected: true, balance_amount: amount, currency: "INR", source: "shiprocket_api" });
    }

    const { data: order, error: orderError } = await db.from("orders")
      .select("id,customer_id,subtotal,delivery_fee,delivery_quote,delivery_address,payment_method,payment_status,status,created_at")
      .eq("id", orderId).maybeSingle();
    if (orderError || !order) return json({ error: "Order not found" }, 404);
    if (isCustomer && order.customer_id !== authData.user.id) return json({ error: "You can only create delivery for your own order." }, 403);
    if (isCustomer && order.status === "cancelled") return json({ error: "Cancelled orders cannot be shipped." }, 409);
    if (action === "cancel_order") {
      if (isSeller) return json({ error: "Sellers cannot cancel customer orders through this action." }, 403);
      if (isCustomer && order.customer_id !== authData.user.id) return json({ error: "You can only cancel your own order." }, 403);
      if (!["pending", "confirmed"].includes(String(order.status || "").toLowerCase())) return json({ error: "This order is no longer cancellable." }, 409);
      const { data: priorCancellation, error: priorCancellationError } = await db
        .from("customer_order_cancellation_requests").select("id").eq("order_id", orderId).limit(1).maybeSingle();
      if (priorCancellationError) return json({ error: "Could not verify the existing cancellation request." }, 500);
      if (priorCancellation) return json({ error: "A cancellation request already exists for this order." }, 409);
      const { data: cancellationShipments, error: cancellationLookupError } = await db
        .from("shiprocket_shipments").select("id,shipment_id,shiprocket_order_id,awb_code,current_status,pickup_status,raw_tracking")
        .eq("order_id", orderId);
      if (cancellationLookupError) return json({ error: "Could not verify Shiprocket shipment state." }, 500);
      const rows = cancellationShipments || [];
      const handedOver = rows.some((s: any) => {
        const status = String(s.current_status || "").toLowerCase().replaceAll("_", " ").replaceAll("-", " ");
        return /picked\s*up|out for pickup|in transit|out for delivery|delivered|shipment collected/.test(status)
          || ["picked_up", "completed"].includes(String(s.pickup_status || "").toLowerCase());
      });
      if (handedOver) return json({ error: "The parcel has been handed to the courier. Customer cancellation is no longer available." }, 409);
      if (rows.length > 0) {
        const awbs = [...new Set(rows.map((s: any) => String(s.awb_code || "").trim()).filter(Boolean))];
        const shiprocketOrderIds = [...new Set(rows.map((s: any) => Number(s.shiprocket_order_id)).filter((v: number) => Number.isSafeInteger(v) && v > 0))];
        if (shiprocketOrderIds.length) {
          const cancelled = await call("/orders/cancel", "POST", { ids: shiprocketOrderIds });
          if (Number(cancelled?.status_code) >= 400 || Number(cancelled?.status) === 400) {
            throw new Error(cancelled?.message || "Shiprocket could not cancel the order.");
          }
        } else if (awbs.length) {
          const cancelled = await call("/orders/cancel/shipment/awbs", "POST", { awbs });
          if (Number(cancelled?.status_code) >= 400 || Number(cancelled?.status) === 400) {
            throw new Error(cancelled?.error_msg || cancelled?.message || "Shiprocket could not cancel the AWB shipment.");
          }
        }
        const now = new Date().toISOString();
        for (const shipment of rows) {
          const previousRaw = shipment.raw_tracking && typeof shipment.raw_tracking === "object" ? shipment.raw_tracking : {};
          const { error: updateError } = await db.from("shiprocket_shipments").update({
            current_status: "CANCELLATION REQUESTED",
            raw_tracking: { ...previousRaw, cancellation: { requested_at: now, source: "customer_order_cancellation" } },
            updated_at: now,
          }).eq("id", shipment.id);
          if (updateError) throw new Error("Shiprocket cancellation was sent, but local shipment status could not be updated. Refresh tracking before retrying.");
        }
      }
      return json({ connected: true, cancelled: true, shiprocket_orders: rows.length, message: rows.length ? "Shiprocket cancellation requested. Courier confirmation may take time." : "No Shiprocket shipment existed; order can be cancelled." });
    }
    const orderSplit=order.delivery_quote?.delivery_cost_split||{customer_percent:configuredCustomerPercent,seller_percent:configuredSellerPercent,workly_mart_percent:configuredWorklyMartPercent};
    const customerPercent=Number(orderSplit.customer_percent),sellerPercent=Number(orderSplit.seller_percent),worklyMartPercent=Number(orderSplit.workly_mart_percent);
    if(![customerPercent,sellerPercent,worklyMartPercent].every(Number.isFinite)||Math.abs(customerPercent+sellerPercent+worklyMartPercent-100)>0.001)throw new Error("This order has an invalid saved delivery cost split.");

    if (isCustomer && order.payment_method !== "cod" && order.payment_status !== "paid") return json({ error: "Online payment must be verified before delivery booking." }, 409);

    const { data: items, error: itemsError } = await db.from("order_items")
      .select("id,quantity,unit_price,seller_id,products(id,name,management_mode,shipping_weight_kg,shipping_length_cm,shipping_breadth_cm,shipping_height_cm,shipping_package_type)")
      .eq("order_id", orderId);
    if (itemsError || !items?.length) return json({ error: "Order has no products" }, 422);

    // Never route Workly Mart Managed inventory through the seller's personal pickup address.
    // SRF inbound/order creation requires the seller's activated SRF account and warehouse workflow.
    const worklyManagedItems = items.filter((item: any) => String(item.products?.management_mode || "seller") === "workly_mart");
    if (worklyManagedItems.length) {
      return json({
        connected: false,
        code: "SRF_ONBOARDING_REQUIRED",
        error: "This order contains Workly Mart Managed products. It has been stopped safely because Shiprocket Fulfilment warehouse order creation is not yet configured for this account. Complete SRF onboarding, confirm the warehouse pickup location and enable the official SRF order workflow before booking. No seller-pickup shipment was created.",
        workly_managed_items: worklyManagedItems.length,
      }, 409);
    }

    const groups = new Map<string, any[]>();
    for (const item of items) {
      const sellerId = item.seller_id || item.products?.seller_id;
      if (!sellerId) throw new Error("A product has no seller assigned; pickup cannot be determined.");
      if (isSeller && String(sellerId) !== authorizedSellerId) continue;
      if (requestedSellerId && String(sellerId) !== requestedSellerId) continue;
      groups.set(sellerId, [...(groups.get(sellerId) || []), item]);
    }
    if (!groups.size) return json({ error: "No products for this seller were found in the order." }, 403);

    const { data: customer } = await db.from("profiles").select("full_name,phone")
      .eq("id", order.customer_id).maybeSingle();
    const { data: customerAuth } = await db.auth.admin.getUserById(order.customer_id);
    const address = order.delivery_address || {};
    const destinationCountry = String(address.country_code || "IN").toUpperCase();
    if (destinationCountry !== "IN") {
      return json({ error: "Workly Farm currently supports deliveries within India only. International delivery will be enabled in a later phase. No shipment action was performed." }, 409);
    }
    const missing = ["name", "phone", "address", "state", "pincode"]
      .filter((key) => !String(address[key] || "").trim());
    if (!String(address.city || address.district || "").trim()) missing.push("city/district");
    if (missing.length) return json({ error: "Customer delivery address missing: " + missing.join(", ") }, 422);

    if (action === "create_shipment") {
      const results = [];
      for (const [sellerId, sellerItems] of groups) {
        const { data: seller } = await db.from("seller_profiles")
          .select("id,store_name,pickup_contact_name,pickup_phone,pickup_email,pickup_address_line1,pickup_address_line2,pickup_landmark,pickup_city,pickup_district,pickup_state,pickup_pincode,shiprocket_pickup_location_name,pickup_address_verified")
          .eq("id", sellerId).maybeSingle();
        if (!seller) throw new Error("Seller pickup profile not found: " + sellerId);

        const contact = String(seller.pickup_contact_name || "").trim();
        const pickupPhone = String(seller.pickup_phone || "").trim();
        const line1 = String(seller.pickup_address_line1 || "").trim();
        const line2 = String(seller.pickup_address_line2 || seller.pickup_landmark || "").trim();
        const pickupCity = String(seller.pickup_city || seller.pickup_district || "").trim();
        const pickupState = String(seller.pickup_state || "").trim();
        const pickupPin = String(seller.pickup_pincode || "").trim();
        const pickupEmail = String(seller.pickup_email || "").trim();
        const pickupAddress = [line1, line2].filter(Boolean).join(", ");
        if (!contact || !/^[6-9][0-9]{9}$/.test(pickupPhone) || pickupAddress.length < 10 ||
            pickupCity.length < 2 || !pickupState || !/^\d{6}$/.test(pickupPin) ||
            !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(pickupEmail)) {
          throw new Error("Seller " + seller.store_name + " pickup contact/address is incomplete.");
        }

        const pickupName = String(seller.shiprocket_pickup_location_name || ("WF" + sellerId.replaceAll("-", "").slice(-10))).slice(0, 36);
        const needsPickupRegistration = seller.pickup_address_verified !== true;
        // Shiprocket requires a street/house/plot number in a newly registered pickup address.
        if (needsPickupRegistration && !/\d/.test(line1)) {
          throw new Error("Seller Delivery Pickup Address is incomplete: add the house, plot, or road number in Seller Profile > Delivery Pickup Address. Saved address cannot be registered with Shiprocket yet.");
        }
        if (needsPickupRegistration && !/^[A-Za-z0-9]+$/.test(pickupName)) {
          throw new Error("Pickup location name must contain letters and numbers only. Update the saved pickup location name.");
        }
        const customerName = String(address.name || customer?.full_name || "WORKLY FARM Customer").trim();
        const nameParts = customerName.split(/\s+/);

        // One order-item unit is one physical parcel. Never combine products or
        // multiple quantities into a single Shiprocket package.
        const parcelUnits: Array<{ item: any; unitIndex: number; units: number; weight: number; length: number; breadth: number; height: number; packageType: string }> = [];
        for (const item of sellerItems) {
          const quantity = Number(item.quantity || 0);
          const weight = Number(item.products?.shipping_weight_kg || 0);
          const length = Number(item.products?.shipping_length_cm || 0);
          const breadth = Number(item.products?.shipping_breadth_cm || 0);
          const height = Number(item.products?.shipping_height_cm || 0);
          if (!Number.isInteger(quantity) || quantity <= 0 ||
              ![weight, length, breadth, height].every((v) => Number.isFinite(v) && v > 0)) {
            throw new Error("Delivery booking is waiting because a product is missing valid per-unit shipping weight or packed dimensions. Update the product listing before checkout.");
          }
          const packageType = String(item.products?.shipping_package_type || "separate_packages");
          if (!["single_package", "separate_packages"].includes(packageType)) {
            throw new Error("Product has an invalid packaging choice. Ask the seller to update the product listing.");
          }
          const parcelCount = packageType === "single_package" ? 1 : quantity;
          const unitsPerParcel = packageType === "single_package" ? quantity : 1;
          for (let unitIndex = 1; unitIndex <= parcelCount; unitIndex++) {
            parcelUnits.push({ item, unitIndex, units: unitsPerParcel, weight: weight * unitsPerParcel, length, breadth, height, packageType });
          }
        }

        const sellerQuote = (order.delivery_quote?.rates || []).find((r: any) => r.seller_id === sellerId);
        const quoteParcelFor = (parcel: any) => (sellerQuote?.parcels || []).find((q: any) =>
          Number(q.units_per_parcel) === Number(parcel.units) &&
          Number(q.weight_kg) === Number(parcel.weight) &&
          Number(q.length_cm) === Number(parcel.length) &&
          Number(q.breadth_cm) === Number(parcel.breadth) &&
          Number(q.height_cm) === Number(parcel.height)
        );
        for (const parcel of parcelUnits) {
          const item = parcel.item;
          const itemId = String(item.id);
          const existing = await db.from("shiprocket_shipments").select("*")
            .eq("order_id", orderId).eq("seller_id", sellerId)
            .eq("order_item_id", itemId).eq("unit_index", parcel.unitIndex).maybeSingle();
          if (existing.data?.shipment_id) {
            results.push(existing.data);
            continue;
          }

          const productId = String(item.products?.id || "product");
          const itemToken = itemId.replaceAll("-", "").slice(-8);
          const shiprocketOrderRef = ("WF" + orderId.replaceAll("-", "").slice(0, 8) + itemToken + "U" + parcel.unitIndex).slice(0, 32);
          const unitPrice = Number(item.unit_price || 0);
          const parcelSubtotal = unitPrice * parcel.units;
          const quoteParcel = quoteParcelFor(parcel);
          if (!quoteParcel) throw new Error("The saved shared delivery quote does not match this parcel. Refresh checkout delivery rates before booking.");
          const shippingPerParcel = Number(quoteParcel.customer_share_per_parcel ?? 0);
          const codAmount = order.payment_method === "cod" ? Number((parcelSubtotal + shippingPerParcel).toFixed(2)) : 0;
          const rateQuery = new URLSearchParams({
            pickup_postcode: pickupPin, delivery_postcode: String(address.pincode),
            weight: String(parcel.weight), cod: order.payment_method === "cod" ? "1" : "0",
            declared_value: String(parcelSubtotal), length: String(parcel.length),
            breadth: String(parcel.breadth), height: String(parcel.height),
          });
          const rateResponse = await call("/courier/serviceability/?" + rateQuery.toString());
          const rateOptions = (rateResponse.data?.available_courier_companies || rateResponse.available_courier_companies || [])
            .filter((x: any) => Number.isFinite(Number(x.courier_company_id || x.id)) && Number.isFinite(Number(x.rate ?? x.freight_charge)));
          if (!rateOptions.length) throw new Error("No delivery courier is available for this parcel's PIN-code route.");
          // Re-check live rates for this exact parcel and route at booking time.
          // Prefer the lowest real courier quote; ETA is the tie-breaker.
          // Use only the courier shown in the saved checkout quote; never silently switch to a different-priced courier.
          const selectedCourier = rateOptions.find((x: any) =>
            String(x.courier_company_id || x.id) === String(quoteParcel.courier_id)
          );
          if (!selectedCourier) throw new Error("The courier quoted at checkout is no longer available. Refresh delivery rates before booking; no higher-priced courier will be booked automatically.");
          const actualCourierRate = Number(selectedCourier.rate ?? selectedCourier.freight_charge);
          const customerShareAtCheckout = shippingPerParcel;
          const sellerShareAtBooking = Math.min(Number((actualCourierRate * sellerPercent / 100).toFixed(2)), Math.max(0, Number((actualCourierRate - customerShareAtCheckout).toFixed(2))));
          const worklyMartShareAtBooking = Math.max(0, Number((actualCourierRate - customerShareAtCheckout - sellerShareAtBooking).toFixed(2)));
          const payload: Record<string, unknown> = {
            mode: String(selectedCourier.mode === 1 ? "Air" : selectedCourier.mode === 0 ? "Surface" : selectedCourier.mode || "Surface"),
            courier_id: Number(selectedCourier.courier_company_id || selectedCourier.id),
            request_pickup: false,
            print_label: true,
            generate_manifest: true,
            order_id: shiprocketOrderRef,
            order_date: new Date(order.created_at).toISOString().slice(0, 16).replace("T", " "),
            pickup_location: pickupName,
            billing_customer_name: nameParts[0] || customerName,
            billing_last_name: nameParts.slice(1).join(" ") || "-",
            billing_address: String(address.address),
            billing_address_2: String(address.address2 || address.landmark || ""),
            billing_city: String(address.city || address.district),
            billing_state: String(address.state),
            billing_country: "India",
            billing_pincode: String(address.pincode),
            billing_email: String(customerAuth.user?.email || address.email || ""),
            billing_phone: String(address.phone || customer?.phone || "").replace(/\\D/g, ""),
            // Send the recipient address explicitly so the carrier invoice/label
            // does not rely on the billing-is-shipping shortcut.
            shipping_is_billing: "0",
            shipping_customer_name: nameParts[0] || customerName,
            shipping_last_name: nameParts.slice(1).join(" ") || "-",
            shipping_address: String(address.address || ""),
            shipping_address_2: String(address.address2 || address.landmark || ""),
            shipping_city: String(address.city || address.district || ""),
            shipping_state: /^gujrat$/i.test(String(address.state || "")) ? "Gujarat" : String(address.state || ""),
            shipping_country: "India",
            shipping_pincode: String(address.pincode || ""),
            shipping_phone: String(address.phone || customer?.phone || "").replace(/\\D/g, ""),
            shipping_email: String(customerAuth.user?.email || address.email || ""),
            order_items: [{
              name: item.products?.name || "Farm product",
              sku: productId,
              units: parcel.units,
              selling_price: unitPrice,
              discount: "0",
            }],
            payment_method: order.payment_method === "cod" ? "COD" : "Prepaid",
            sub_total: Math.round(parcelSubtotal),
            shipping_charges: shippingPerParcel,
            cod_amount: codAmount,
            length: parcel.length,
            breadth: parcel.breadth,
            height: parcel.height,
            weight: parcel.weight,
          };

          if (needsPickupRegistration) {
            payload.vendor_details = {
              email: pickupEmail,
              phone: pickupPhone,
              name: contact,
              address: pickupAddress,
              address_2: line2,
              city: pickupCity,
              state: pickupState,
              country: "India",
              pin_code: Number(pickupPin),
              pickup_location: pickupName,
            };
          }

          // Reuse an already-created Shiprocket shipment on retries. Recreating the
          // same parcel can create duplicate courier orders and duplicate wallet charges.
          const { data: existingShipment, error: existingShipmentError } = await db.from("shiprocket_shipments")
            .select("id,shipment_id,shiprocket_order_id,awb_code,raw_tracking,current_status,pickup_status")
            .eq("order_id", orderId).eq("seller_id", sellerId)
            .eq("order_item_id", itemId).eq("unit_index", parcel.unitIndex)
            .maybeSingle();
          if (existingShipmentError) throw existingShipmentError;
          const priorCreate = existingShipment?.raw_tracking?.create;
          const created = existingShipment?.shipment_id
            ? (priorCreate || {})
            : await call("/shipments/create/forward-shipment", "POST", payload);
          const shipmentData = created.payload || created.data?.payload || created;
          const shipmentId = shipmentData.shipment_id || (existingShipment?.shipment_id ? Number(existingShipment.shipment_id) : null);
          if (!shipmentId) throw new Error(shipmentData.message || "Delivery service did not return a shipment ID.");
          let awb = String(existingShipment?.awb_code || shipmentData.awb_code || "").trim() || null;
          let awbAssignment: any = null;
          let awbAssignmentError: string | null = null;
          // Shiprocket's forward-shipment creation can return a shipment ID without an AWB.
          // AWB assignment is a separate, wallet-charging booking operation. Never treat HTTP
          // 200 alone as success: Shiprocket reports assignment failures in awb_assign_status.
          if (!awb) {
            try {
              awbAssignment = await call("/courier/assign/awb", "POST", {
                shipment_id: Number(shipmentId),
                courier_id: Number(selectedCourier.courier_company_id || selectedCourier.id),
                is_return: 0,
              });
              const assigned = awbAssignment?.response?.data || awbAssignment?.data || awbAssignment?.payload || {};
              const assignStatus = Number(awbAssignment?.awb_assign_status ?? assigned?.awb_assign_status);
              const assignedAwb = String(assigned?.awb_code || awbAssignment?.awb_code || "").trim();
              if (assignStatus !== 1 || !assignedAwb) {
                throw new Error(
                  awbAssignment?.message || assigned?.awb_assign_error ||
                  assigned?.message || "Shiprocket did not confirm AWB assignment."
                );
              }
              awb = assignedAwb;
              shipmentData.courier_name = assigned?.courier_name || shipmentData.courier_name;
            } catch (error) {
              awbAssignmentError = error instanceof Error ? error.message : String(error);
            }
          }
          const tracking = awb ? await call("/courier/track/awb/" + encodeURIComponent(String(awb))) : {};
          let invoice: any = {};
          try { invoice = await call("/orders/print/invoice", "POST", { ids: [Number(shipmentData.order_id)] }); }
          catch (invoiceError) { console.warn("Invoice generation was not available for this parcel", invoiceError); }
          const pickupAdded = shipmentData.pickup_location_added === 1 || shipmentData.pickup_location_added === true;
          if (needsPickupRegistration && (pickupAdded || shipmentData.order_created === 1 || created.status === 1)) {
            await db.from("seller_profiles").update({
              shiprocket_pickup_location_name: pickupName,
              pickup_address_verified: true,
            }).eq("id", sellerId);
          }

          const row = {
            order_id: orderId,
            seller_id: sellerId,
            order_item_id: itemId,
            unit_index: parcel.unitIndex,
            units_per_parcel: parcel.units,
            parcel_label: String(item.products?.name || "Product") + (parcel.packageType === "single_package" ? " • Combined Package (" + parcel.units + " Units)" : " • Unit " + parcel.unitIndex),
            shiprocket_order_id: String(shipmentData.order_id || ""),
            shipment_id: String(shipmentId),
            awb_code: awb ? String(awb) : null,
            delivery_charge: Number(Number(selectedCourier.rate ?? selectedCourier.freight_charge).toFixed(2)),
            delivery_charge_source: "booking_rate_estimate",
            delivery_charge_breakdown: {
              source: "live_shiprocket_serviceability_at_booking",
              split_rule: { customer_percent: customerPercent, seller_percent: sellerPercent, workly_mart_percent: worklyMartPercent },
              customer_share_locked_at_checkout: customerShareAtCheckout,
              seller_share_at_booking: sellerShareAtBooking,
              workly_mart_share_at_booking: worklyMartShareAtBooking,
              courier_name: selectedCourier.courier_name || null,
              courier_id: Number(selectedCourier.courier_company_id || selectedCourier.id),
              estimated_rate: Number(Number(selectedCourier.rate ?? selectedCourier.freight_charge).toFixed(2)),
              etd: selectedCourier.etd || null,
              etd_hours: selectedCourier.etd_hours ?? null,
              weight_kg: parcel.weight,
              dimensions_cm: { length: parcel.length, breadth: parcel.breadth, height: parcel.height },
            },
            courier_name: shipmentData.courier_name || selectedCourier.courier_name || null,
            tracking_url: tracking.tracking_data?.track_url || shipmentData.tracking_url || null,
            label_url: shipmentData.label_url || null,
            manifest_url: shipmentData.manifest_url || null,
            current_status: shipmentData.pickup_generated ? "PICKUP SCHEDULED" : (awb ? "AWB ASSIGNED" : (awbAssignmentError ? "AWB ASSIGNMENT FAILED" : "SHIPMENT CREATED")),
            pickup_status: shipmentData.pickup_generated ? "scheduled" : "pending",
            pickup_requested_at: shipmentData.pickup_generated ? new Date().toISOString() : null,
            pickup_request_id: null,
            pickup_error: null,
            raw_tracking: { create: created, awb_assignment: awbAssignment, awb_assignment_error: awbAssignmentError, tracking, invoice, package_details: { weight_kg: parcel.weight, length_cm: parcel.length, breadth_cm: parcel.breadth, height_cm: parcel.height, units: parcel.units, package_type: parcel.packageType, source: "seller_selected_product_packaging_type", order_item_id: itemId, unit_index: parcel.unitIndex, calculated_at: new Date().toISOString() } },
            updated_at: new Date().toISOString(),
          };
          const { data: saved, error: saveError } = await db.from("shiprocket_shipments")
            .upsert(row, { onConflict: "order_id,seller_id,order_item_id,unit_index" }).select().single();
          if (saveError) throw saveError;
          results.push(saved);
        }
      }
      return json({ connected: true, shipments: results });
    }

    const sellerId = isSeller ? authorizedSellerId : requestedSellerId;
    let query = db.from("shiprocket_shipments").select("*").eq("order_id", orderId);
    if (sellerId) query = query.eq("seller_id", sellerId);
    const { data: shipments, error: shipmentError } = await query;
    if (shipmentError) throw shipmentError;
    if (!shipments?.length) return json({ error: "No Shiprocket shipments found" }, 404);

    const results = [];
    for (const shipment of shipments) {
      if (action === "request_pickup") {
        if (!shipment.shipment_id) {
          results.push({ id: shipment.id, error: "Shiprocket shipment ID is missing; pickup cannot be requested." });
          continue;
        }
        let pickupReady = shipment;
        if (!shipment.awb_code) {
          const savedCourierId = Number(shipment.delivery_charge_breakdown?.courier_id);
          if (!Number.isSafeInteger(savedCourierId) || savedCourierId <= 0) {
            results.push({ id: shipment.id, error: "Saved courier selection is missing. Refresh courier rates and create a new booking." });
            continue;
          }
          try {
            const assignment = await call("/courier/assign/awb", "POST", {
              shipment_id: Number(shipment.shipment_id),
              courier_id: savedCourierId,
              is_return: 0,
            });
            const assigned = assignment?.response?.data || assignment?.data || assignment?.payload || {};
            const assignStatus = Number(assignment?.awb_assign_status ?? assigned?.awb_assign_status);
            const awb = String(assigned?.awb_code || assignment?.awb_code || "").trim();
            if (assignStatus !== 1 || !awb) {
              throw new Error(assignment?.message || assigned?.awb_assign_error || assigned?.message || "Shiprocket did not confirm AWB assignment.");
            }
            const { data: saved, error: saveError } = await db.from("shiprocket_shipments").update({
              awb_code: awb,
              courier_name: assigned?.courier_name || shipment.courier_name,
              current_status: "AWB ASSIGNED",
              raw_tracking: { ...(shipment.raw_tracking || {}), awb_assignment: assignment },
              updated_at: new Date().toISOString(),
            }).eq("id", shipment.id).select().single();
            if (saveError) throw saveError;
            pickupReady = saved;
          } catch (error) {
            const message = error instanceof Error ? error.message : String(error);
            await db.from("shiprocket_shipments").update({
              current_status: "AWB ASSIGNMENT FAILED",
              raw_tracking: { ...(shipment.raw_tracking || {}), awb_assignment_error: message },
              updated_at: new Date().toISOString(),
            }).eq("id", shipment.id);
            results.push({ id: shipment.id, error: "AWB assignment failed: " + message });
            continue;
          }
        }
        results.push(await schedulePickup(pickupReady));
        continue;
      }

      if (!shipment.awb_code) {
        results.push({ id: shipment.id, error: "AWB is not assigned yet" });
        continue;
      }
      const tracking = await call("/courier/track/awb/" + encodeURIComponent(shipment.awb_code));
      const trackingData = tracking.tracking_data || {};
      const status = trackingData.shipment_status || trackingData.current_status || shipment.current_status;
      // Shipment detail is not a verified final freight invoice.
      // Keep charge pending until reconciled against the Shiprocket bill.
      const deliveryCharge: number | null = null;
      const { data: updated, error } = await db.from("shiprocket_shipments")
        .update({
          current_status: String(status),
          current_status_id: trackingData.shipment_status_id || trackingData.current_status_id || null,
          etd: trackingData.etd || null,
          tracking_url: trackingData.track_url || shipment.tracking_url,
          ...(deliveryCharge === null ? {} : { delivery_charge: deliveryCharge }),
          raw_tracking: { tracking, charge_reconciliation: "pending_verified_invoice" },
          updated_at: new Date().toISOString(),
        }).eq("id", shipment.id).select().single();
      if (error) throw error;
      if (["delivered", "delivery completed", "successfully delivered"].includes(String(status).toLowerCase())) {
        const { error: settlementError } = await db.rpc("settle_seller_wallet_for_shipment", {
          p_shipment_id: shipment.id,
          p_delivery_charge: null,
        });
        if (settlementError) throw settlementError;
      }
      results.push(updated);
    }
    return json({ connected: true, shipments: results });
  } catch (error) {
    console.error("shiprocket-api", error);
    return json({ error: error instanceof Error ? error.message : "Shiprocket request failed" }, 500);
  }
});

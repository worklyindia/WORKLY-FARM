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

function etaDays(value: unknown, hoursValue?: unknown): number | null {
 const hours=Number(hoursValue);
 if(Number.isFinite(hours)&&hours>=0)return hours/24;
 const s=String(value??"").trim().toLowerCase();
 if(!s)return null;
 if(/same\s*day|today/.test(s))return 0;
 if(/tomorrow|next\s*day/.test(s))return 1;
 const m=s.match(/(\d+(?:\.\d+)?)\s*(hour|hr|day|week)/);
 if(!m)return null;
 const amount=Number(m[1]);
 return /hour|hr/.test(m[2])?amount/24:/week/.test(m[2])?amount*7:amount;
}
function meetsSpeed(option: any, preference: string): boolean {
 if(preference==="economy")return true;
 const days=etaDays(option.etd??option.estimated_delivery_days,option.etd_hours);
 if(days===null)return false;
 if(preference==="same_day")return days<1;
 if(preference==="next_day")return days<=1;
 if(preference==="express")return days<=3;
 if(preference==="standard")return days<=5;
 return false;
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
    const { data: profile } = await db.from("profiles").select("role").eq("id", authData.user.id).maybeSingle();
    const isAdmin = profile?.role === "admin";
    const isSeller = profile?.role === "seller";
    const isCustomer = !isAdmin && !isSeller;
    const body = await req.json();
    const action = String(body.action || "");
    const orderId = String(body.order_id || "");
    const requestedSellerId = String(body.seller_id || "");
    if (!["create_shipment", "refresh_tracking", "request_pickup", "wallet_balance"].includes(action) || (action !== "wallet_balance" && !orderId)) return json({ error: "Unsupported action or missing order_id" }, 400);
    if (action === "wallet_balance" && !isAdmin) return json({ error: "Admin access required" }, 403);
    if (isCustomer && action !== "create_shipment") return json({ error: "Customer access is limited to automatic shipment creation for their own paid/COD order." }, 403);

    let authorizedSellerId = "";
    if (isSeller) {
      const { data: sellerProfile } = await db.from("seller_profiles").select("id").eq("user_id", authData.user.id).maybeSingle();
      authorizedSellerId = String(sellerProfile?.id || "");
      if (!authorizedSellerId || requestedSellerId !== authorizedSellerId) return json({ error: "You can only manage your own seller orders" }, 403);
      const { data: ownedItem } = await db.from("order_items").select("id").eq("order_id", orderId).eq("seller_id", authorizedSellerId).limit(1).maybeSingle();
      if (!ownedItem) return json({ error: "This order does not belong to your store" }, 403);
    }
    if (!Deno.env.get("SHIPROCKET_API_EMAIL") || !Deno.env.get("SHIPROCKET_API_PASSWORD")) {
      return json({ connected: false, code: "SHIPROCKET_NOT_CONFIGURED", error: "Add Shiprocket API credentials in Supabase Edge Function Secrets." }, 409);
    }

    const token = await getToken();
    const call = async (path: string, method = "GET", payload?: unknown) => {
      const response = await fetch(base + path, {
        method,
        headers: { "Content-Type": "application/json", Authorization: "Bearer " + token },
        ...(payload ? { body: JSON.stringify(payload) } : {}),
      });
      const data = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(data.message || JSON.stringify(data.errors || data) || "Shiprocket request failed.");
      return data;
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
    if (isCustomer && order.payment_method !== "cod" && order.payment_status !== "paid") return json({ error: "Online payment must be verified before delivery booking." }, 409);

    const { data: items, error: itemsError } = await db.from("order_items")
      .select("id,quantity,unit_price,seller_id,products(id,name,shipping_weight_kg,shipping_length_cm,shipping_breadth_cm,shipping_height_cm,shipping_package_type,shipping_speed_preference)")
      .eq("order_id", orderId);
    if (itemsError || !items?.length) return json({ error: "Order has no products" }, 422);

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

        const sellerShippingCharge = Number(((order.delivery_quote?.rates || [])
          .filter((r: any) => r.seller_id === sellerId && r.delivery_payer === "customer")
          .reduce((sum: number, r: any) => sum + Number(r.estimated_charge || 0), 0)).toFixed(2));
        const shippingPerParcel = parcelUnits.length ? Number((sellerShippingCharge / parcelUnits.length).toFixed(2)) : 0;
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
          const codAmount = order.payment_method === "cod" ? Number((parcelSubtotal + shippingPerParcel).toFixed(2)) : 0;
          const speedPreference = String(item.products?.shipping_speed_preference || "standard");
          if (!["same_day", "next_day", "express", "standard", "economy"].includes(speedPreference)) throw new Error("Product has an invalid delivery speed preference.");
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
          const eligibleCouriers = rateOptions.filter((option: any) => meetsSpeed(option, speedPreference));
          if (!eligibleCouriers.length) {
            throw new Error("The selected " + speedPreference.replace("_", " ") + " delivery option is not available for this PIN-code route. No slower service was booked.");
          }
          const selectedCourier = [...eligibleCouriers].sort((a: any, b: any) =>
            Number(a.rate ?? a.freight_charge) - Number(b.rate ?? b.freight_charge)
          )[0];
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
            billing_email: String(address.email || customerAuth.user?.email || ""),
            billing_phone: String(address.phone || customer?.phone || ""),
            shipping_is_billing: "1",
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

          const created = await call("/shipments/create/forward-shipment", "POST", payload);
          const shipmentData = created.payload || created.data?.payload || created;
          const shipmentId = shipmentData.shipment_id;
          if (!shipmentId) throw new Error(shipmentData.message || "Delivery service did not return a shipment ID.");
          const awb = shipmentData.awb_code || null;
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
            parcel_label: String(item.products?.name || "Product") + (parcel.packageType === "single_package" ? " • Combined Package (" + parcel.units + " Units)" : " • Unit " + parcel.unitIndex),
            shiprocket_order_id: String(shipmentData.order_id || ""),
            shipment_id: String(shipmentId),
            awb_code: awb ? String(awb) : null,
            delivery_charge: null,
            courier_name: shipmentData.courier_name || null,
            tracking_url: tracking.tracking_data?.track_url || shipmentData.tracking_url || null,
            label_url: shipmentData.label_url || null,
            manifest_url: shipmentData.manifest_url || null,
            current_status: shipmentData.pickup_generated ? "PICKUP SCHEDULED" : (awb ? "AWB ASSIGNED" : "SHIPMENT CREATED"),
            raw_tracking: { create: created, tracking, invoice, package_details: { weight_kg: parcel.weight, length_cm: parcel.length, breadth_cm: parcel.breadth, height_cm: parcel.height, units: parcel.units, package_type: parcel.packageType, source: "seller_selected_product_packaging_type", order_item_id: itemId, unit_index: parcel.unitIndex, calculated_at: new Date().toISOString() } },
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
        // Pickup requests are idempotent: never submit the same parcel twice.
        if (String(shipment.current_status || "").toLowerCase().includes("pickup scheduled")) {
          results.push(shipment);
          continue;
        }
        if (!shipment.awb_code) {
          results.push({ id: shipment.id, error: "AWB is not assigned yet" });
          continue;
        }
        const pickup = await call("/courier/generate/pickup", "POST", { shipment_id: [Number(shipment.shipment_id)] });
        const manifest = await call("/manifests/generate", "POST", { shipment_id: [Number(shipment.shipment_id)] });
        const { data: updated, error } = await db.from("shiprocket_shipments")
          .update({
            current_status: "PICKUP SCHEDULED",
            manifest_url: manifest.manifest_url || shipment.manifest_url,
            raw_tracking: { previous: shipment.raw_tracking, pickup, manifest },
            updated_at: new Date().toISOString(),
          }).eq("id", shipment.id).select().single();
        if (error) throw error;
        results.push(updated);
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

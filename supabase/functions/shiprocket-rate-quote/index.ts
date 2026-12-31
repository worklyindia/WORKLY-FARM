import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const cors={"Access-Control-Allow-Origin":"*","Access-Control-Allow-Headers":"authorization, x-client-info, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS"};
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...cors,"Content-Type":"application/json"}});
const base="https://apiv2.shiprocket.in/v1/external";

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


async function token(){
 const email=Deno.env.get("SHIPROCKET_API_EMAIL"),password=Deno.env.get("SHIPROCKET_API_PASSWORD");
 if(!email||!password)throw new Error("Delivery rates are not configured yet.");
 const r=await fetch(base+"/auth/login",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({email,password})});
 const d=await r.json();if(!r.ok||!d.token)throw new Error(d.message||"Delivery rate authentication failed.");return d.token as string;
}
Deno.serve(async(req:Request)=>{
 if(req.method==="OPTIONS")return new Response("ok",{headers:cors});
 if(req.method!=="POST")return json({error:"Method not allowed"},405);
 try{
  const url=Deno.env.get("SUPABASE_URL")!,anon=Deno.env.get("SUPABASE_ANON_KEY")!,service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const auth=req.headers.get("Authorization");if(!auth)return json({error:"Sign in required"},401);
  const caller=createClient(url,anon,{global:{headers:{Authorization:auth}},auth:{persistSession:false}});
  const {data:who,error:authError}=await caller.auth.getUser();if(authError||!who.user)return json({error:"Invalid session"},401);
  const body=await req.json(),pin=String(body.delivery_pincode||"").trim(),payment=String(body.payment_method||"cod");
  const destinationCountry=String(body.delivery_country_code||body.country_code||"IN").trim().toUpperCase();
  if(!/^[A-Z]{2}$/.test(destinationCountry))return json({error:"Select a valid destination country."},422);
  if(destinationCountry!=="IN")return json({error:"Workly Farm currently supports delivery within India only. International delivery will be enabled later."},409);
  if(!/^\d{6}$/.test(pin))return json({error:"Enter a valid 6-digit delivery PIN code."},422);
  if(!["cod","razorpay"].includes(payment))return json({error:"Unsupported payment method."},422);
  const db=createClient(url,service,{auth:{persistSession:false,autoRefreshToken:false}});
  const {data:limitRows,error:limitError}=await db.rpc("consume_api_rate_limit",{p_subject_id:who.user.id,p_scope:"shiprocket-rate-quote",p_limit:8,p_window_seconds:60});
  if(limitError){console.error("rate limit check failed",limitError);return json({error:"Rate limit protection temporarily unavailable. Please retry shortly."},503);}
  const limitRow=Array.isArray(limitRows)?limitRows[0]:limitRows;
  if(!limitRow?.allowed)return new Response(JSON.stringify({error:"Too many delivery quote requests. Please wait before trying again.",retry_after_seconds:limitRow?.retry_after_seconds??60}),{status:429,headers:{...cors,"Content-Type":"application/json","Retry-After":String(limitRow?.retry_after_seconds??60)}});
  const {data:costSettings,error:costSettingsError}=await db.from("shared_delivery_cost_settings").select("customer_percent,seller_percent,workly_mart_percent,is_enabled").eq("id",1).single();
  if(costSettingsError||!costSettings)throw new Error("Shared delivery cost settings are unavailable.");
  const customerPercent=Number(costSettings.customer_percent),sellerPercent=Number(costSettings.seller_percent),worklyMartPercent=Number(costSettings.workly_mart_percent);
  if(!costSettings.is_enabled||![customerPercent,sellerPercent,worklyMartPercent].every(Number.isFinite)||Math.abs(customerPercent+sellerPercent+worklyMartPercent-100)>0.001)throw new Error("Shared delivery cost percentages must be enabled and total exactly 100%.");
  if(destinationCountry!=="IN"&&body.action!=="seller_product_quote"){
   const {data:cart,error:cartError}=await db.from("cart_items").select("quantity,products(id,name,price,hsn_code,shipping_weight_kg,shipping_length_cm,shipping_breadth_cm,shipping_height_cm,shipping_package_type,seller_id)").eq("user_id",who.user.id);
   if(cartError)throw cartError;if(!cart?.length)return json({error:"Your cart is empty."},422);
   const groups=new Map<string,any[]>();for(const row of cart){const p=row.products;if(!p?.seller_id)throw new Error("A product is missing its seller.");groups.set(p.seller_id,[...(groups.get(p.seller_id)||[]),row]);}
   const {data:sellers,error:sellerError}=await db.from("seller_profiles").select("id,store_name,pickup_pincode,pickup_country_code,delivery_charge_payer").in("id",[...groups.keys()]);
   if(sellerError)throw sellerError;
   const t=await token(),rates:any[]=[];
   for(const [sellerId,items] of groups){
    const seller=sellers?.find((x:any)=>x.id===sellerId);if(!seller)throw new Error("Seller pickup profile not found.");
    if(String(seller.pickup_country_code||"IN")!=="IN")throw new Error("International pickup from outside India is not enabled for this seller account yet.");
    const products=items.map((r:any)=>r.products),hsn=products.map((p:any)=>String(p.hsn_code||"").trim());
    if(hsn.some((x:string)=>!/^\d{8,15}$/.test(x)))throw new Error("International delivery requires an 8–15 digit HSN Code for every product. Ask the seller to complete Product Customs Details.");
    const packs=items.map((r:any)=>({q:Number(r.quantity),w:Number(r.products?.shipping_weight_kg),l:Number(r.products?.shipping_length_cm),b:Number(r.products?.shipping_breadth_cm),h:Number(r.products?.shipping_height_cm)}));
    if(packs.some(p=>![p.q,p.w,p.l,p.b,p.h].every(Number.isFinite)||p.q<=0||p.w<=0||p.l<=0||p.b<=0||p.h<=0))throw new Error("A product is missing valid packed weight or dimensions.");
    const weight=Number(packs.reduce((sum,p)=>sum+p.q*p.w,0).toFixed(3)),length=Math.max(...packs.map(p=>p.l)),breadth=Math.max(...packs.map(p=>p.b)),height=Math.max(...packs.map(p=>p.h));
    const declared=items.reduce((sum:number,r:any)=>sum+Number(r.products.price)*Number(r.quantity),0);
    const orderValues=items.map((r:any)=>String(Number(r.products.price)*Number(r.quantity)));
    const qs=new URLSearchParams({delivery_country:destinationCountry,delivery_postcode:pin,weight:String(weight),cod:"0",pickup_postcode:String(seller.pickup_pincode||""),length:String(length),breadth:String(breadth),height:String(height),hsn_codes:hsn.join(","),order_values:orderValues.join(","),recommended_val:"6"});
    const rr=await fetch(base+"/international/courier/serviceability?"+qs.toString(),{headers:{Authorization:"Bearer "+t}});
    const rd=await rr.json();if(!rr.ok)throw new Error(rd.message||"International delivery serviceability check failed.");
    if(rd.is_heavy||rd.is_marine)throw new Error("This parcel needs a special international freight quote. Standard automatic checkout is not available for this shipment type.");
    const options=rd.data?.available_courier_companies||[];
    const valid=options.map((x:any)=>({courier_id:x.courier_company_id||x.id||null,courier:String(x.courier_name||"International Delivery"),rate:Number(x.rate??x.freight_charge??NaN),currency:String(rd.currency||""),etd:x.etd||x.estimated_delivery_days||null,rating:x.rating??null,mode:x.mode||"International"})).filter((x:any)=>Number.isFinite(x.rate)&&x.rate>=0);
    if(!valid.length)throw new Error("No international delivery service is available for this seller and destination country.");
    const chosen=[...valid].sort((a:any,b:any)=>a.rate-b.rate)[0];
    rates.push({seller_id:sellerId,store_name:seller.store_name||"Seller",delivery_payer:"seller",selection:"automatic_shiprocket_recommended_lowest_available",estimated_charge:Number(chosen.rate.toFixed(2)),currency:chosen.currency,courier:chosen.courier,courier_id:chosen.courier_id,estimated_delivery:chosen.etd,delivery_mode:chosen.mode,weight_kg:weight,length_cm:length,breadth_cm:breadth,height_cm:height,hsn_codes:hsn});
   }
   const cartItems=cart.map((r:any)=>({product_id:r.products.id,quantity:Number(r.quantity)})).sort((a:any,b:any)=>String(a.product_id).localeCompare(String(b.product_id)));
   const quote={international:true,destination_country_code:destinationCountry,destination_country:destinationCountry,delivery_pincode:pin,payment_method:payment,cod_available:false,customer_delivery_fee:0,rates,cart_items:cartItems,quoted_at:new Date().toISOString(),customs_notice:"Import duties, taxes and customs clearance charges may be payable by the recipient unless the confirmed invoice terms state otherwise."};
   const {data:saved,error:saveError}=await db.from("delivery_quotes").insert({customer_id:who.user.id,quote,expires_at:new Date(Date.now()+10*60*1000).toISOString()}).select("id,expires_at").single();
   if(saveError)throw saveError;
   return json({quote_id:saved.id,...quote,expires_at:saved.expires_at});
  }
  if(body.action==="seller_product_quote"){
   const pin=String(body.delivery_pincode||"").trim(),productId=String(body.product_id||"").trim();
   if(!/^\d{6}$/.test(pin))return json({error:"A valid destination PIN code is required."},422);
   const {data:seller}=await db.from("seller_profiles").select("id,pickup_pincode").eq("user_id",who.user.id).maybeSingle();
   if(!seller)return json({error:"Seller profile not found."},403);
   let product:any=null;
   if(productId){
    const {data,error:productError}=await db.from("products").select("id,name,price,shipping_weight_kg,shipping_length_cm,shipping_breadth_cm,shipping_height_cm,shipping_package_type").eq("id",productId).eq("seller_id",seller.id).maybeSingle();
    if(productError)throw productError;if(!data)return json({error:"Product not found for this seller."},404);product=data;
   }else{
    product={name:"New Product",price:0,shipping_weight_kg:body.weight_kg,shipping_length_cm:body.length_cm,shipping_breadth_cm:body.breadth_cm,shipping_height_cm:body.height_cm,shipping_package_type:body.package_type||"separate_packages"};
   }
   const pickup=String(seller.pickup_pincode||"").trim();
   if(!/^\d{6}$/.test(pickup))return json({error:"Complete your Delivery Pickup PIN code in Store Settings first."},422);
   const weight=Number(product.shipping_weight_kg),length=Number(product.shipping_length_cm),breadth=Number(product.shipping_breadth_cm),height=Number(product.shipping_height_cm);
   if(![weight,length,breadth,height].every(x=>Number.isFinite(x)&&x>0))return json({error:"Save valid packed weight and dimensions on the product first."},422);
   const t=await token();
   const qs=new URLSearchParams({pickup_postcode:pickup,delivery_postcode:pin,weight:String(weight),cod:"0",declared_value:String(product.price||0),length:String(length),breadth:String(breadth),height:String(height)});
   const rr=await fetch(base+"/courier/serviceability/?"+qs.toString(),{headers:{Authorization:"Bearer "+t}});
   const rd=await rr.json();if(!rr.ok)throw new Error(rd.message||"Could not fetch delivery rates.");
   const raw=rd.data?.available_courier_companies||rd.available_courier_companies||[];
   const couriers=raw.map((x:any)=>({courier_company_id:x.courier_company_id||x.id||null,courier_name:x.courier_name||"Delivery Service",rate:Number(x.rate??x.freight_charge??NaN),etd:x.etd||x.estimated_delivery_days||null,etd_hours:x.etd_hours??null,mode:x.mode===1?"Air":x.mode===0?"Surface":(x.mode||"Not Provided"),chargeable_weight:x.chargeable_weight??x.chargeable_weight_in_kgs??null,rating:x.rating??null,cod_charges:x.cod_charges??null,other_charges:x.other_charges??null})).filter((x:any)=>Number.isFinite(x.rate)&&x.rate>=0).sort((a:any,b:any)=>a.rate-b.rate||etaHours(a)-etaHours(b));
   return json({product_name:product.name,pickup_pincode:pickup,delivery_pincode:pin,package_type:product.shipping_package_type||"separate_packages",weight_kg:weight,couriers});
  }
  const {data:cart,error:cartError}=await db.from("cart_items").select("quantity,products(id,name,price,shipping_weight_kg,shipping_length_cm,shipping_breadth_cm,shipping_height_cm,shipping_package_type,seller_id)").eq("user_id",who.user.id);
  if(cartError)throw cartError;if(!cart?.length)return json({error:"Your cart is empty."},422);
  const groups=new Map<string,any[]>();
  for(const row of cart){const p=row.products;if(!p?.seller_id)throw new Error("A product is missing its seller.");groups.set(p.seller_id,[...(groups.get(p.seller_id)||[]),row]);}
  const {data:sellers,error:sellerError}=await db.from("seller_profiles").select("id,store_name,pickup_pincode,delivery_charge_payer").in("id",[...groups.keys()]);
  if(sellerError)throw sellerError;
  const t=await token();
  const rates:any[]=[];
  for(const [sellerId,rows] of groups){
   const seller=sellers?.find((s:any)=>s.id===sellerId);if(!seller)throw new Error("Seller pickup profile not found.");
   const pickup=String(seller.pickup_pincode||"");if(!/^\d{6}$/.test(pickup))throw new Error("Seller pickup PIN code is incomplete. Ask the seller to update pickup details.");
   const parcelSpecs:any[]=[];
   for(const row of rows){
    const quantity=Number(row.quantity),product=row.products;
    const unitWeight=Number(product?.shipping_weight_kg),length=Number(product?.shipping_length_cm),breadth=Number(product?.shipping_breadth_cm),height=Number(product?.shipping_height_cm);
    if(![quantity,unitWeight,length,breadth,height].every(Number.isFinite)||quantity<=0||unitWeight<=0||length<=0||breadth<=0||height<=0)throw new Error("A product is missing packed weight or dimensions. Ask the seller to update its shipping details.");
    const packageType=String(product?.shipping_package_type||"separate_packages");
    if(!["single_package","separate_packages"].includes(packageType))throw new Error("A product has an invalid packaging choice. Ask the seller to update its shipping details.");
    const parcelCount=packageType==="single_package"?1:quantity;
    const unitsPerParcel=packageType==="single_package"?quantity:1;
    const parcelWeight=Number((unitWeight*unitsPerParcel).toFixed(3));
    const declaredValue=Number((Number(product.price||0)*unitsPerParcel).toFixed(2));
    const key=[parcelWeight,length,breadth,height,declaredValue].join("|");
    const existing=parcelSpecs.find((p:any)=>p.key===key);
    if(existing)existing.count+=parcelCount;
    else parcelSpecs.push({key,weight:parcelWeight,length,breadth,height,declared_value:declaredValue,count:parcelCount,package_type:packageType,units_per_parcel:unitsPerParcel});
   }
   const parcelRates:any[]=[];
   for(let index=0;index<parcelSpecs.length;index++){
    const parcel=parcelSpecs[index];
    const qs=new URLSearchParams({pickup_postcode:pickup,delivery_postcode:pin,weight:String(parcel.weight),cod:payment==="cod"?"1":"0",declared_value:String(parcel.declared_value),length:String(parcel.length),breadth:String(parcel.breadth),height:String(parcel.height)});
    const rr=await fetch(base+"/courier/serviceability/?"+qs.toString(),{headers:{Authorization:"Bearer "+t}});
    const rd=await rr.json();if(!rr.ok)throw new Error(rd.message||"Could not fetch delivery rate.");
    const options=rd.data?.available_courier_companies||rd.available_courier_companies||[];
    const valid=options.map((x:any)=>({courier_id:x.courier_company_id||x.id||null,rate:Number(x.rate??x.freight_charge??NaN),courier:String(x.courier_name||"Delivery Partner"),etd:x.etd||x.estimated_delivery_days||null,etd_hours:x.etd_hours??null,mode:x.mode===1?"Air":x.mode===0?"Surface":(x.mode||"Not Provided")})).filter((x:any)=>Number.isFinite(x.rate)&&x.rate>=0);
    if(!valid.length)throw new Error("No delivery service is available for seller pickup PIN "+pickup+" to your PIN "+pin+" (parcel group "+(index+1)+").");
    // Prefer the lowest real courier quote; ETA is the tie-breaker.
    const selected=[...valid].sort((a:any,b:any)=>a.rate-b.rate||etaHours(a)-etaHours(b))[0];
    const unitRate=Number(selected.rate.toFixed(2));
    const customerSharePerParcel=Number((unitRate*customerPercent/100).toFixed(2));
    const sellerSharePerParcel=Number((unitRate*sellerPercent/100).toFixed(2));
    const platformSharePerParcel=Number((unitRate-customerSharePerParcel-sellerSharePerParcel).toFixed(2));
    parcelRates.push({parcel_group:index+1,parcel_count:parcel.count,package_type:parcel.package_type,units_per_parcel:parcel.units_per_parcel,weight_kg:parcel.weight,length_cm:parcel.length,breadth_cm:parcel.breadth,height_cm:parcel.height,estimated_charge_per_parcel:unitRate,estimated_charge:Number((unitRate*parcel.count).toFixed(2)),customer_share_per_parcel:customerSharePerParcel,seller_share_per_parcel:sellerSharePerParcel,workly_mart_share_per_parcel:platformSharePerParcel,customer_share:Number((customerSharePerParcel*parcel.count).toFixed(2)),seller_share:Number((sellerSharePerParcel*parcel.count).toFixed(2)),workly_mart_share:Number((platformSharePerParcel*parcel.count).toFixed(2)),courier:selected.courier,courier_id:selected.courier_id,estimated_delivery:selected.etd,estimated_delivery_hours:Number.isFinite(etaHours(selected))?etaHours(selected):null,delivery_mode:selected.mode});
   }
   const estimatedCharge=Number(parcelRates.reduce((sum:number,p:any)=>sum+p.estimated_charge,0).toFixed(2));
   const parcelCount=parcelSpecs.reduce((sum:number,p:any)=>sum+p.count,0);
   const totalWeight=Number(parcelSpecs.reduce((sum:number,p:any)=>sum+p.weight*p.count,0).toFixed(3));
   const length=Math.max(...parcelSpecs.map((p:any)=>p.length)),breadth=Math.max(...parcelSpecs.map((p:any)=>p.breadth)),height=Math.max(...parcelSpecs.map((p:any)=>p.height));
   const uniqueCouriers=[...new Set(parcelRates.map((p:any)=>p.courier))];
   const uniqueCourierIds=[...new Set(parcelRates.map((p:any)=>p.courier_id))];
   const uniqueEtas=[...new Set(parcelRates.map((p:any)=>p.estimated_delivery).filter(Boolean))];
   const uniqueModes=[...new Set(parcelRates.map((p:any)=>p.delivery_mode))];
   const etaValues=parcelRates.map((p:any)=>p.estimated_delivery_hours).filter((v:any)=>v!==null);
   const maxEta=etaValues.length?Math.max(...etaValues):null;
   const customerShare=Number(parcelRates.reduce((sum:number,p:any)=>sum+p.customer_share,0).toFixed(2));
   const sellerShare=Number(parcelRates.reduce((sum:number,p:any)=>sum+p.seller_share,0).toFixed(2));
   const platformShare=Number(parcelRates.reduce((sum:number,p:any)=>sum+p.workly_mart_share,0).toFixed(2));
   rates.push({seller_id:sellerId,store_name:seller.store_name||"Seller",delivery_payer:"shared",selection:"automatic_cheapest_available_per_parcel",estimated_charge:estimatedCharge,customer_delivery_fee:customerShare,seller_delivery_share:sellerShare,workly_mart_subsidy:platformShare,courier:uniqueCouriers.length===1?uniqueCouriers[0]:"Multiple Couriers",courier_id:uniqueCourierIds.length===1?uniqueCourierIds[0]:null,estimated_delivery:uniqueEtas.length===1?uniqueEtas[0]:uniqueEtas.join(" / "),estimated_delivery_hours:maxEta,delivery_mode:uniqueModes.length===1?uniqueModes[0]:"Multiple",weight_kg:totalWeight,length_cm:length,breadth_cm:breadth,height_cm:height,parcel_count:parcelCount,parcels:parcelRates});
  }
  const customerFee=Number(rates.reduce((s,x)=>s+Number(x.customer_delivery_fee||0),0).toFixed(2));
  const sellerFee=Number(rates.reduce((s,x)=>s+Number(x.seller_delivery_share||0),0).toFixed(2));
  const worklyMartSubsidy=Number(rates.reduce((s,x)=>s+Number(x.workly_mart_subsidy||0),0).toFixed(2));
  const totalCourierCost=Number(rates.reduce((s,x)=>s+Number(x.estimated_charge||0),0).toFixed(2));
  const cartItems=cart.map((row:any)=>({product_id:row.products.id,quantity:Number(row.quantity)})).sort((a:any,b:any)=>String(a.product_id).localeCompare(String(b.product_id)));
  const quote={customer_delivery_fee:customerFee,seller_delivery_estimate:sellerFee,workly_mart_delivery_subsidy:worklyMartSubsidy,total_courier_estimate:totalCourierCost,delivery_cost_split:{customer_percent:customerPercent,seller_percent:sellerPercent,workly_mart_percent:worklyMartPercent},rates,address_validation:{delivery_pincode:pin,format_valid:true,all_seller_routes_serviceable:rates.length===groups.size,checks:rates.map((r:any)=>({seller_id:r.seller_id,serviceable:true,courier:r.courier,estimated_delivery:r.estimated_delivery}))},cart_items:cartItems,delivery_pincode:pin,payment_method:payment,quoted_at:new Date().toISOString()};
  const {data:saved,error:saveError}=await db.from("delivery_quotes").insert({customer_id:who.user.id,quote,expires_at:new Date(Date.now()+10*60*1000).toISOString()}).select("id,expires_at").single();
  if(saveError)throw saveError;
  return json({quote_id:saved.id,...quote,expires_at:saved.expires_at});
 }catch(e){console.error("shiprocket-rate-quote",e);return json({error:e instanceof Error?e.message:"Could not calculate delivery rates."},500);}
});
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const cors={"Access-Control-Allow-Origin":"*","Access-Control-Allow-Headers":"authorization, x-client-info, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS"};
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...cors,"Content-Type":"application/json"}});
const base="https://apiv2.shiprocket.in/v1/external";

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
  if(!/^\d{6}$/.test(pin))return json({error:"Enter a valid 6-digit delivery PIN code."},422);
  if(!["cod","razorpay"].includes(payment))return json({error:"Unsupported payment method."},422);
  const db=createClient(url,service,{auth:{persistSession:false,autoRefreshToken:false}});
  if(body.action==="seller_product_quote"){
   const pin=String(body.delivery_pincode||"").trim(),productId=String(body.product_id||"").trim();
   if(!/^\\d{6}$/.test(pin))return json({error:"A valid destination PIN code is required."},422);
   const {data:seller}=await db.from("seller_profiles").select("id,pickup_pincode").eq("user_id",who.user.id).maybeSingle();
   if(!seller)return json({error:"Seller profile not found."},403);
   let product:any=null;
   if(productId){
    const {data,error:productError}=await db.from("products").select("id,name,price,shipping_weight_kg,shipping_length_cm,shipping_breadth_cm,shipping_height_cm,shipping_package_type").eq("id",productId).eq("seller_id",seller.id).maybeSingle();
    if(productError)throw productError;if(!product)return json({error:"Product not found for this seller."},404);
   }else{
    product={name:"New Product",price:0,shipping_weight_kg:body.weight_kg,shipping_length_cm:body.length_cm,shipping_breadth_cm:body.breadth_cm,shipping_height_cm:body.height_cm,shipping_package_type:body.package_type||"separate_packages"};
   }
   const pickup=String(seller.pickup_pincode||"").trim();
   if(!/^\\d{6}$/.test(pickup))return json({error:"Complete your Delivery Pickup PIN code in Store Settings first."},422);
   const weight=Number(product.shipping_weight_kg),length=Number(product.shipping_length_cm),breadth=Number(product.shipping_breadth_cm),height=Number(product.shipping_height_cm);
   if(![weight,length,breadth,height].every(x=>Number.isFinite(x)&&x>0))return json({error:"Save valid packed weight and dimensions on the product first."},422);
   const t=await token();
   const qs=new URLSearchParams({pickup_postcode:pickup,delivery_postcode:pin,weight:String(weight),cod:"0",declared_value:String(product.price||0),length:String(length),breadth:String(breadth),height:String(height)});
   const rr=await fetch(base+"/courier/serviceability/?"+qs.toString(),{headers:{Authorization:"Bearer "+t}});
   const rd=await rr.json();if(!rr.ok)throw new Error(rd.message||"Could not fetch delivery rates.");
   const raw=rd.data?.available_courier_companies||rd.available_courier_companies||[];
   const couriers=raw.map((x:any)=>({courier_company_id:x.courier_company_id||x.id||null,courier_name:x.courier_name||"Delivery Service",rate:Number(x.rate??x.freight_charge??NaN),etd:x.etd||x.estimated_delivery_days||null,etd_hours:x.etd_hours??null,mode:x.mode===1?"Air":x.mode===0?"Surface":(x.mode||"Not Provided"),chargeable_weight:x.chargeable_weight??x.chargeable_weight_in_kgs??null,rating:x.rating??null,cod_charges:x.cod_charges??null,other_charges:x.other_charges??null})).filter((x:any)=>Number.isFinite(x.rate)&&x.rate>=0).sort((a:any,b:any)=>a.rate-b.rate);
   return json({product_name:product.name,pickup_pincode:pickup,delivery_pincode:pin,package_type:product.shipping_package_type||"separate_packages",weight_kg:weight,couriers});
  }
  const {data:cart,error:cartError}=await db.from("cart_items").select("quantity,products(id,name,price,shipping_weight_kg,shipping_length_cm,shipping_breadth_cm,shipping_height_cm,shipping_package_type,shipping_speed_preference,seller_id)").eq("user_id",who.user.id);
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
   const packs=rows.map((r:any)=>({q:Number(r.quantity),w:Number(r.products?.shipping_weight_kg),l:Number(r.products?.shipping_length_cm),b:Number(r.products?.shipping_breadth_cm),h:Number(r.products?.shipping_height_cm)}));
   if(packs.some(p=>![p.q,p.w,p.l,p.b,p.h].every(Number.isFinite)||p.q<=0||p.w<=0||p.l<=0||p.b<=0||p.h<=0))throw new Error("A product is missing packed weight or dimensions. Ask the seller to update its shipping details.");
   const weight=Number(packs.reduce((s,p)=>s+p.q*p.w,0).toFixed(3));
   const length=Math.max(...packs.map(p=>p.l)),breadth=Math.max(...packs.map(p=>p.b)),height=Math.max(...packs.map(p=>p.h));
   const declared=rows.reduce((s:number,r:any)=>s+Number(r.products.price)*Number(r.quantity),0);
   const qs=new URLSearchParams({pickup_postcode:pickup,delivery_postcode:pin,weight:String(weight),cod:payment==="cod"?"1":"0",declared_value:String(declared),length:String(length),breadth:String(breadth),height:String(height)});
   const rr=await fetch(base+"/courier/serviceability/?"+qs.toString(),{headers:{Authorization:"Bearer "+t}});
   const rd=await rr.json();if(!rr.ok)throw new Error(rd.message||"Could not fetch delivery rate.");
   const options=rd.data?.available_courier_companies||rd.available_courier_companies||[];
   const valid=options.map((x:any)=>({courier_id:x.courier_company_id||x.id||null,rate:Number(x.rate??x.freight_charge??x.rto_charges??NaN),courier:String(x.courier_name||"Delivery Partner"),etd:x.etd||x.estimated_delivery_days||null,etd_hours:x.etd_hours??null,mode:x.mode===1?"Air":x.mode===0?"Surface":(x.mode||"Not Provided")})).filter((x:any)=>Number.isFinite(x.rate)&&x.rate>=0);
   if(!valid.length)throw new Error("No delivery service is available for seller pickup PIN "+pickup+" to your PIN "+pin+".");
   const preferences=[...new Set(rows.map((r:any)=>String(r.products?.shipping_speed_preference||"standard")))];
   if(preferences.length>1)throw new Error("Your cart contains products with different delivery speed preferences from the same seller. Please place separate orders.");
   const speedPreference=preferences[0]||"standard";
   const eligible=valid.filter((x:any)=>meetsSpeed(x,speedPreference));
   if(!eligible.length)throw new Error("The selected "+speedPreference.replace("_"," ")+" delivery option is not available for this seller-to-customer PIN-code route. Choose another delivery speed or PIN code.");
   const selected=[...eligible].sort((a:any,b:any)=>a.rate-b.rate)[0],payer="seller";
   rates.push({seller_id:sellerId,store_name:seller.store_name||"Seller",delivery_payer:payer,speed_preference:speedPreference,estimated_charge:Number(selected.rate.toFixed(2)),courier:selected.courier,courier_id:selected.courier_id,estimated_delivery:selected.etd,delivery_mode:selected.mode,weight_kg:weight,length_cm:length,breadth_cm:breadth,height_cm:height});
  }
  const customerFee=0;
  const sellerFee=Number(rates.reduce((s,x)=>s+x.estimated_charge,0).toFixed(2));
  const cartItems=cart.map((row:any)=>({product_id:row.products.id,quantity:Number(row.quantity)})).sort((a:any,b:any)=>String(a.product_id).localeCompare(String(b.product_id)));
  const quote={customer_delivery_fee:customerFee,seller_delivery_estimate:sellerFee,rates,address_validation:{delivery_pincode:pin,format_valid:true,all_seller_routes_serviceable:rates.length===groups.size,checks:rates.map((r:any)=>({seller_id:r.seller_id,serviceable:true,courier:r.courier,estimated_delivery:r.estimated_delivery}))},cart_items:cartItems,delivery_pincode:pin,payment_method:payment,quoted_at:new Date().toISOString()};
  const {data:saved,error:saveError}=await db.from("delivery_quotes").insert({customer_id:who.user.id,quote,expires_at:new Date(Date.now()+10*60*1000).toISOString()}).select("id,expires_at").single();
  if(saveError)throw saveError;
  return json({quote_id:saved.id,...quote,expires_at:saved.expires_at});
 }catch(e){console.error("shiprocket-rate-quote",e);return json({error:e instanceof Error?e.message:"Could not calculate delivery rates."},500);}
});
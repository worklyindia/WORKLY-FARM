import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json"}});
Deno.serve(async(req:Request)=>{
 if(req.method!=="POST")return json({error:"Method not allowed"},405);
 try{
  const expected=Deno.env.get("SHIPROCKET_WEBHOOK_TOKEN"),supplied=req.headers.get("x-api-key");if(!expected||!supplied||supplied!==expected)return json({error:"Unauthorized"},401);
  const payload=await req.json(),awb=String(payload.awb||payload.awb_code||"").trim(),status=String(payload.current_status||payload.shipment_status||payload.status||"").trim();if(!awb||!status)return json({error:"awb and status are required"},422);
  const db=createClient(Deno.env.get("SUPABASE_URL")!,Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,{auth:{persistSession:false,autoRefreshToken:false}});
  const {data:shipment,error:lookup}=await db.from("shiprocket_shipments").select("id,order_id,shipment_id,delivery_charge").eq("awb_code",awb).maybeSingle();if(lookup)throw lookup;if(!shipment)return json({received:true,matched:false});
  const timeText=payload.current_timestamp||payload.event_time||null,eventTime=timeText&&!Number.isNaN(Date.parse(timeText))?new Date(timeText).toISOString():null,location=String(payload.location||payload.current_location||"").trim()||null,remarks=String(payload.remarks||payload.activity||"").trim()||null,statusId=Number(payload.shipment_status_id||payload.current_status_id||0)||null;
  const {error:eventError}=await db.from("shiprocket_tracking_events").upsert({shipment_id:shipment.id,awb_code:awb,status,status_id:statusId,event_time:eventTime,location,remarks,payload},{onConflict:"awb_code,status,event_time,location",ignoreDuplicates:true});if(eventError)throw eventError;
  const chargeCandidate=payload.freight_charge??payload.shipping_charges??payload.delivery_charge??payload.charges?.freight_charge??payload.charges?.shipping_charges??null;
  const parsedCharge=chargeCandidate===null?null:Number(chargeCandidate);
  let deliveryCharge=parsedCharge!==null&&Number.isFinite(parsedCharge)&&parsedCharge>=0?parsedCharge:(shipment.delivery_charge===null?null:Number(shipment.delivery_charge));
  if(deliveryCharge===null && shipment.shipment_id){
   try{
    const email=Deno.env.get("SHIPROCKET_API_EMAIL"),password=Deno.env.get("SHIPROCKET_API_PASSWORD");
    if(email&&password){
     const auth=await fetch("https://apiv2.shiprocket.in/v1/external/auth/login",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({email,password})});
     const authData=await auth.json();
     if(auth.ok&&authData.token){
      const detailResponse=await fetch("https://apiv2.shiprocket.in/v1/external/shipments/"+encodeURIComponent(String(shipment.shipment_id)),{headers:{Authorization:"Bearer "+authData.token,"Content-Type":"application/json"}});
      const detailBody=await detailResponse.json();
      const detail=detailBody.data||detailBody;
      const detailCharge=detail.freight_charge??detail.freight_charges??detail.shipping_charges??detail.charges?.freight_charge??detail.charges?.shipping_charges??null;
      const amount=detailCharge===null?null:Number(detailCharge);
      if(detailResponse.ok&&amount!==null&&Number.isFinite(amount)&&amount>=0)deliveryCharge=amount;
     }
    }
   }catch(chargeLookupError){console.warn("Shiprocket actual charge lookup deferred",chargeLookupError);}
  }
  const {error:updateError}=await db.from("shiprocket_shipments").update({current_status:status,current_status_id:statusId,raw_tracking:payload,etd:payload.etd&&!Number.isNaN(Date.parse(payload.etd))?new Date(payload.etd).toISOString():null,...(deliveryCharge===null?{}:{delivery_charge:deliveryCharge}),updated_at:new Date().toISOString()}).eq("id",shipment.id);if(updateError)throw updateError;
  const norm=status.toLowerCase();
  if(["delivered","delivery completed","successfully delivered"].includes(norm)){
   const {data:settlement,error:settlementError}=await db.rpc("settle_seller_wallet_for_shipment",{p_shipment_id:shipment.id,p_delivery_charge:deliveryCharge});
   if(settlementError)throw settlementError;
   console.log("seller wallet settlement",settlement);
  }
  if(["delivered","delivery completed","successfully delivered"].includes(norm)){
   const {data:all,error:allError}=await db.from("shiprocket_shipments").select("current_status").eq("order_id",shipment.order_id);if(allError)throw allError;
   if(all?.length&&all.every((x:any)=>["delivered","delivery completed","successfully delivered"].includes(String(x.current_status).toLowerCase()))){const {error}=await db.from("orders").update({status:"delivered"}).eq("id",shipment.order_id);if(error)throw error;}
  }else if(norm.includes("transit")||norm.includes("pickup")||norm.includes("picked")||norm.includes("out for delivery")||norm.includes("reached")||norm==="shipped"||norm==="in transit"){
   const {error}=await db.from("orders").update({status:"shipped"}).eq("id",shipment.order_id);if(error)throw error;
  }
  return json({received:true,matched:true});
 }catch(e){console.error("shiprocket-webhook",e);return json({error:e instanceof Error?e.message:"Webhook processing failed"},500);}
});

import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json"}});
const base="https://apiv2.shiprocket.in/v1/external";
function ndrEvidence(payload:any) {
 const scans=Array.isArray(payload.scans)?payload.scans:[];
 const history=Array.isArray(payload.history)?payload.history:[];
 const latest=history.length?history[history.length-1]:{};
 const reason=String(payload.ndr_reason||payload.reason||payload.remarks||latest.reason||latest.remarks||"").trim();
 const combined=(reason+" "+scans.map((x:any)=>String(x.activity||x["sr-status-label"]||x.status||x.remarks||"")).join(" ")).toLowerCase();
 let classification="unknown";
 if(/seller|pickup not ready|seller unavailable|shipment not handed over/.test(combined)) classification="seller_fault_candidate";
 else if(/courier|delivery agent|fake attempt|no delivery attempt|operational issue/.test(combined)) classification="courier_fault_candidate";
 else if(/address incorrect|incomplete address|wrong address|pincode mismatch/.test(combined)) classification="address_issue_candidate";
 else if(/customer refused|consignee refused|buyer refused|customer rejected/.test(combined)) classification="customer_fault_candidate";
 const buyer=String(payload.sms_response||payload.customer_response||payload.buyer_response||latest.sms_response||latest.customer_response||"").trim()||null;
 const proof=String(payload.proof_recording||payload.proof_image||payload.proof_url||latest.proof_recording||latest.proof_image||"").trim()||null;
 return {reason:reason||null,classification,buyer,proof};
}
async function syncNdr(payload:any,db:any,shipmentId:string) {
 const e=ndrEvidence(payload);
 const {error}=await db.from("shiprocket_shipments").update({
  ndr_reason:e.reason,ndr_classification:e.classification,ndr_buyer_response:e.buyer,
  ndr_proof_reference:e.proof,ndr_payload:payload,ndr_evidence_source:"tracking_webhook",
  ndr_last_synced_at:new Date().toISOString(),ndr_review_status:"pending_review",
  updated_at:new Date().toISOString()
 }).eq("id",shipmentId);
 if(error)throw error;
 // Candidate classification is for triage only. No trust event is created here.
}
Deno.serve(async(req:Request)=>{
 let auditDb:any=null,auditId:string|null=null;
 const markAudit=async(patch:Record<string,unknown>)=>{if(auditDb&&auditId){const {error}=await auditDb.from("shiprocket_webhook_events").update(patch).eq("id",auditId);if(error)console.error("shiprocket audit update failed",error);}};
 if(req.method!=="POST")return json({error:"Method not allowed"},405);
 try{
  const expected=Deno.env.get("SHIPROCKET_WEBHOOK_TOKEN"),supplied=req.headers.get("x-api-key");if(!expected||!supplied||supplied!==expected)return json({error:"Unauthorized"},401);
  const payload=await req.json(),awb=String(payload.awb||payload.awb_code||payload.awb_number||"").trim(),status=String(payload.current_status||payload.shipment_status||payload.status||payload.activity||payload.event||"").trim();
  const db=createClient(Deno.env.get("SUPABASE_URL")!,Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,{auth:{persistSession:false,autoRefreshToken:false}});
  auditDb=db;
  const eventTimeRaw=payload.current_timestamp||payload.event_time||payload.updated_at||null;
  const auditEventTime=eventTimeRaw&&!Number.isNaN(Date.parse(eventTimeRaw))?new Date(eventTimeRaw).toISOString():null;
  const eventType=String(payload.event||payload.webhook_event||payload.event_type||payload.current_status||payload.shipment_status||payload.status||"unknown").slice(0,120);
  const fingerprintInput=JSON.stringify({awb,payload_event:eventType,event_time:auditEventTime,status:status,location:payload.location||payload.current_location||null,return_order_id:payload.order_id||null});
  const digest=await crypto.subtle.digest("SHA-256",new TextEncoder().encode(fingerprintInput));
  const fingerprint=[...new Uint8Array(digest)].map(x=>x.toString(16).padStart(2,"0")).join("");
  const {data:existingAudit,error:existingAuditError}=await db.from("shiprocket_webhook_events").select("id,duplicate_count,event_status").eq("event_fingerprint",fingerprint).maybeSingle();
  if(existingAuditError)throw existingAuditError;
  if(existingAudit){
   const retryable=String(existingAudit.event_status)==="failed"||String(existingAudit.event_status)==="received";
   if(req.headers.get("x-workly-retry")==="true"||retryable){
    auditId=existingAudit.id;
    const {error:retryResetError}=await db.from("shiprocket_webhook_events").update({event_status:"received",error_message:null,processed_at:null,last_received_at:new Date().toISOString(),duplicate_count:Number(existingAudit.duplicate_count||0)+1}).eq("id",existingAudit.id);
    if(retryResetError)throw retryResetError;
   }else{
    const {error:duplicateError}=await db.from("shiprocket_webhook_events").update({duplicate_count:Number(existingAudit.duplicate_count||0)+1,last_received_at:new Date().toISOString()}).eq("id",existingAudit.id);
    if(duplicateError)throw duplicateError;
    return json({received:true,duplicate:true,logged:true});
   }
  }
  if(!auditId){
   const {data:auditRow,error:auditInsertError}=await db.from("shiprocket_webhook_events").insert({
    event_fingerprint:fingerprint,event_type:eventType,event_status:"received",awb_code:awb||null,status_text:status||null,event_time:auditEventTime,payload,source:"shiprocket_webhook"
   }).select("id").single();
   if(auditInsertError)throw auditInsertError;
   auditId=auditRow.id;
  }
  if(!awb||!status){await markAudit({event_status:"processed",matched:false,processed_at:new Date().toISOString(),error_message:!awb?"Webhook Payload Has No AWB":"Webhook Payload Has No Status"});return json({received:true,matched:false,logged:true,reason:!awb?"missing_awb":"missing_status"});}
  const {data:shipment,error:lookup}=await db.from("shiprocket_shipments").select("id,order_id,shipment_id,delivery_charge").eq("awb_code",awb).maybeSingle();if(lookup)throw lookup;
  if(!shipment){
   const {data:returnShipment,error:returnLookup}=await db.from("shiprocket_returns").select("id").eq("awb_code",awb).maybeSingle();
   if(returnLookup)throw returnLookup;
   if(!returnShipment){await markAudit({event_status:"processed",matched:false,processed_at:new Date().toISOString()});return json({received:true,matched:false,logged:true});}
   const {data:returnRow,error:returnRowError}=await db.from("shiprocket_returns").select("id,order_id,seller_id").eq("id",returnShipment.id).single();
   if(returnRowError)throw returnRowError;
   const {error:returnUpdate}=await db.from("shiprocket_returns").update({
    current_status:status,status:status.toLowerCase().includes("deliver")?"delivered":status,raw_tracking:payload,updated_at:new Date().toISOString()
   }).eq("id",returnShipment.id);
   if(returnUpdate)throw returnUpdate;
   const {error:returnLedgerUpdate}=await db.from("shiprocket_return_shipments").update({current_status:status.toLowerCase().includes("deliver")?"delivered":status,updated_at:new Date().toISOString(),raw_payload:payload}).eq("order_id",returnRow.order_id).eq("seller_id",returnRow.seller_id);
   if(returnLedgerUpdate)throw returnLedgerUpdate;
   const normReturnStatus=status.toLowerCase();
   const reverseDelivered=["delivered","delivery completed","successfully delivered"].includes(normReturnStatus);
   const reverseHandedOver=reverseDelivered||/picked.?up|pickup completed|in transit|received by courier|shipment collected|reached origin/.test(normReturnStatus);
   if(reverseHandedOver){
    const {data:returnChargeSettlement,error:returnChargeSettlementError}=await db.rpc("settle_seller_wallet_return_charges",{p_order_id:returnRow.order_id});
    if(returnChargeSettlementError)throw returnChargeSettlementError;
    console.log("Seller reverse delivery share debit / invoice reconciliation",returnChargeSettlement);
   }
   if(reverseHandedOver){
    const {data:orderSellers,error:sellerError}=await db.from("order_items").select("seller_id").eq("order_id",returnRow.order_id);
    if(sellerError)throw sellerError;
    const sellerIds=[...new Set((orderSellers??[]).map((x:any)=>String(x.seller_id)).filter(Boolean))];
    const {data:allReturns,error:allReturnsError}=await db.from("shiprocket_returns").select("seller_id,current_status").eq("order_id",returnRow.order_id);
    if(allReturnsError)throw allReturnsError;
    const handedOverForAll=sellerIds.length>0&&sellerIds.every((sid:string)=>allReturns?.some((x:any)=>String(x.seller_id)===sid&&(/picked.?up|pickup completed|in transit|received by courier|shipment collected|reached origin/.test(String(x.current_status||"").toLowerCase())||["delivered","delivery completed","successfully delivered"].includes(String(x.current_status||"").toLowerCase()))));
    if(handedOverForAll){
     const {data:returnRequest,error:rrLookupError}=await db.from("return_requests").select("id,return_type,status").eq("order_id",returnRow.order_id).maybeSingle();
     if(rrLookupError)throw rrLookupError;
     if(returnRequest&&String(returnRequest.status||"").toLowerCase()!=="refunded"){
      if(String(returnRequest.status||"").toLowerCase()!=="refund_pending"){
       const {error:rrError}=await db.from("return_requests").update({status:"picked_up",updated_at:new Date().toISOString(),admin_note:"Courier pickup confirmed. Razorpay refund can now be initiated."}).eq("id",returnRequest.id);
       if(rrError)throw rrError;
      }
      const {data:order,error:orderError}=await db.from("orders").select("id,subtotal,payment_method,payment_status").eq("id",returnRow.order_id).maybeSingle();
      if(orderError)throw orderError;
      if(order&&String(order.payment_method||"").toLowerCase()==="razorpay"&&["paid","captured","completed","success"].includes(String(order.payment_status||"").toLowerCase())){
       const refundResponse=await fetch(Deno.env.get("SUPABASE_URL")+"/functions/v1/razorpay-payments",{
        method:"POST",headers:{"Authorization":"Bearer "+Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),"Content-Type":"application/json"},
        body:JSON.stringify({action:"create-refund",return_request_id:returnRequest.id,amount:Number(order.subtotal),return_type:returnRequest.return_type||"customer_changed_mind"})
       });
       const refundBody=await refundResponse.json().catch(()=>({}));
       if(!refundResponse.ok)throw new Error(refundBody.error||"Automatic Razorpay return refund could not be started");
       console.log("Automatic return refund initiated after courier handover",refundBody);
      }
     }
     if(!returnRequest){
      const {data:orderRefund,error:orderRefundLookupError}=await db.from("order_refund_requests").select("id,status").eq("order_id",returnRow.order_id).maybeSingle();
      if(orderRefundLookupError)throw orderRefundLookupError;
      if(orderRefund&&["requested","refund_pending","picked_up"].includes(String(orderRefund.status||"").toLowerCase())){
       const {error:orderRefundUpdateError}=await db.from("order_refund_requests").update({status:"picked_up",admin_note:"Reverse parcel handover confirmed for all sellers. Razorpay refund initiated.",reviewed_at:new Date().toISOString()}).eq("id",orderRefund.id).in("status",["requested","refund_pending","picked_up"]);
       if(orderRefundUpdateError)throw orderRefundUpdateError;
       const refundResponse=await fetch(Deno.env.get("SUPABASE_URL")+"/functions/v1/razorpay-payments",{
        method:"POST",headers:{"Authorization":"Bearer "+Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),"Content-Type":"application/json"},
        body:JSON.stringify({action:"create-refund",order_refund_request_id:orderRefund.id})
       });
       const refundBody=await refundResponse.json().catch(()=>({}));
       if(!refundResponse.ok)throw new Error(refundBody.error||"Automatic order refund could not be started after courier handover");
       console.log("Automatic order refund initiated after reverse courier handover",refundBody);
      }
     }
    }
   }
   await markAudit({event_status:"processed",matched:true,return_id:returnShipment.id,order_id:returnRow.order_id,processed_at:new Date().toISOString()});
   return json({received:true,matched:true,reverse_pickup:true,return_received:reverseDelivered,logged:true});
  }
  const timeText=payload.current_timestamp||payload.event_time||null,eventTime=timeText&&!Number.isNaN(Date.parse(timeText))?new Date(timeText).toISOString():null,location=String(payload.location||payload.current_location||"").trim()||null,remarks=String(payload.remarks||payload.activity||"").trim()||null,statusId=Number(payload.shipment_status_id||payload.current_status_id||0)||null;
  const {error:eventError}=await db.from("shiprocket_tracking_events").upsert({shipment_id:shipment.id,awb_code:awb,status,status_id:statusId,event_time:eventTime,location,remarks,payload},{onConflict:"awb_code,status,event_time,location",ignoreDuplicates:true});if(eventError)throw eventError;
  const deliveryCharge:number|null=null;
  const {error:updateError}=await db.from("shiprocket_shipments").update({current_status:status,current_status_id:statusId,raw_tracking:payload,etd:payload.etd&&!Number.isNaN(Date.parse(payload.etd))?new Date(payload.etd).toISOString():null,...(deliveryCharge===null?{}:{delivery_charge:deliveryCharge}),updated_at:new Date().toISOString()}).eq("id",shipment.id);if(updateError)throw updateError;
  const norm=status.toLowerCase();
  const forwardHandoverConfirmed=/picked.?up|pickup completed|in transit|shipment collected/.test(norm)||norm==="shipped";
  if(forwardHandoverConfirmed){
   const {data:walletHold,error:walletHoldError}=await db.rpc("hold_seller_wallet_on_carrier_handover",{p_shipment_id:shipment.id});
   if(walletHoldError)throw walletHoldError;
   console.log("Seller sale moved to Hold Balance after carrier handover",walletHold);
  }
  // Mirror carrier-confirmed shipment progress into the seller's read-only order view.
  const sellerFulfilmentStatus =
    ["delivered","delivery completed","successfully delivered"].includes(norm) ? "delivered" :
    (norm.includes("transit") || norm.includes("pickup") || norm.includes("picked") || norm.includes("out for delivery") || norm.includes("reached") || norm === "shipped" || norm === "in transit") ? "shipped" :
    norm.includes("cancelled") || norm.includes("canceled") ? "cancelled" : null;
  if (sellerFulfilmentStatus) {
    const { error: fulfilmentSyncError } = await db
      .from("seller_order_fulfillments")
      .update({ status: sellerFulfilmentStatus, updated_at: new Date().toISOString() })
      .eq("order_id", shipment.order_id);
    if (fulfilmentSyncError) throw fulfilmentSyncError;
  }
  if(norm.includes("undelivered")||norm==="ndr"||norm.includes("non delivery"))await syncNdr(payload,db,shipment.id);
  if(["delivered","delivery completed","successfully delivered"].includes(norm)){
   const {data:settlement,error:settlementError}=await db.rpc("settle_seller_wallet_for_shipment",{p_shipment_id:shipment.id,p_delivery_charge:null});
   if(settlementError)throw settlementError;
   console.log("seller wallet delivery credit / charge reconciliation",settlement);
  }
  if(["delivered","delivery completed","successfully delivered"].includes(norm)){
   const {data:all,error:allError}=await db.from("shiprocket_shipments").select("current_status").eq("order_id",shipment.order_id);if(allError)throw allError;
   if(all?.length&&all.every((x:any)=>["delivered","delivery completed","successfully delivered"].includes(String(x.current_status).toLowerCase()))){const {error}=await db.from("orders").update({status:"delivered"}).eq("id",shipment.order_id);if(error)throw error;}
  }else if(norm.includes("transit")||norm.includes("pickup")||norm.includes("picked")||norm.includes("out for delivery")||norm.includes("reached")||norm==="shipped"||norm==="in transit"){
   const {error}=await db.from("orders").update({status:"shipped"}).eq("id",shipment.order_id);if(error)throw error;
  }
  await markAudit({event_status:"processed",matched:true,shipment_id:shipment.id,order_id:shipment.order_id,processed_at:new Date().toISOString()});
  return json({received:true,matched:true,logged:true});
 }catch(e){console.error("shiprocket-webhook",e);await markAudit({event_status:"failed",error_message:e instanceof Error?e.message:"Webhook processing failed",processed_at:new Date().toISOString()});return json({error:e instanceof Error?e.message:"Webhook processing failed"},500);}
});

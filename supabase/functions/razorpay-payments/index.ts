import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { isUuid } from "../_shared/request-idempotency.ts";
import { isTestModeKeyId, matchesRazorpayOrder, mayCreateRazorpayOrder, razorpayReceiptFromKey } from "../_shared/razorpay-idempotency.ts";

const cors = { "Access-Control-Allow-Origin":"*", "Access-Control-Allow-Headers":"authorization, x-client-info, apikey, content-type, x-action, x-razorpay-signature, x-razorpay-event-id", "Access-Control-Allow-Methods":"POST, OPTIONS" };
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...cors,"Content-Type":"application/json"}});
function hex(b:ArrayBuffer){return [...new Uint8Array(b)].map(v=>v.toString(16).padStart(2,"0")).join("");}
async function hmac(secret:string,value:string){const k=await crypto.subtle.importKey("raw",new TextEncoder().encode(secret),{name:"HMAC",hash:"SHA-256"},false,["sign"]);return hex(await crypto.subtle.sign("HMAC",k,new TextEncoder().encode(value)));}
function equal(a:string,b:string){if(a.length!==b.length)return false;let d=0;for(let i=0;i<a.length;i++)d|=a.charCodeAt(i)^b.charCodeAt(i);return d===0;}
const url=Deno.env.get("SUPABASE_URL")!, anon=Deno.env.get("SUPABASE_ANON_KEY")!, service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const admin=createClient(url,service,{auth:{persistSession:false}});

type RazorpayAuditEntity = { [key: string]: any } | null;

const RAZORPAY_AUDIT_CATEGORIES: Record<string, string[]> = {
  payment: ["payment.authorized","payment.failed","payment.captured","payment.dispute.created","payment.dispute.won","payment.dispute.lost","payment.dispute.closed","payment.dispute.under_review","payment.dispute.action_required","payment.downtime.started","payment.downtime.updated","payment.downtime.resolved"],
  order: ["order.paid","order.notification.delivered","order.notification.failed"],
  invoice: ["invoice.paid","invoice.partially_paid","invoice.expired"],
  subscription: ["subscription.authenticated","subscription.paused","subscription.resumed","subscription.activated","subscription.pending","subscription.halted","subscription.charged"],
  settlement: ["settlement.processed"],
  qr_code: ["qr_code.closed","qr_code.created","qr_code.credited"],
  fund_account: ["fund_account.validation.completed","fund_account.validation.failed"],
  refund: ["refund.speed_changed","refund.processed","refund.failed","refund.created"],
  account: ["account.instantly_activated","account.activated_kyc_pending"],
  payment_link: ["payment_link.paid","payment_link.partially_paid","payment_link.expired","payment_link.cancelled"],
  engage: ["engage.rewards.disabled","engage.rewards.enabled","engage.rewards.denomination_disabled","engage.rewards.denomination_enabled","engage.rewards.denomination_updated","engage.rewards.discount_updated","engage.rewards.termsandconditions_updated","engage.rewards.instructions_updated","engage.inventory.low_stock","engage.balance.low_balance"],
};

function razorpayAuditCategory(type: string): string {
  for (const [category, types] of Object.entries(RAZORPAY_AUDIT_CATEGORIES)) {
    if (types.includes(type)) return category;
  }
  return type.split(".")[0] || "other";
}

async function recordRazorpayAuditEvent(event: any, eventId: string | null): Promise<void> {
  try {
    const type = String(event?.event || "unknown");
    const payload = event?.payload ?? {};
    const keys = ["payment","order","refund","dispute","invoice","subscription","settlement","qr_code","fund_account","payment_link","account","payment_downtime","transfer","virtual_account"];
    let entityType: string | null = null;
    let entity: RazorpayAuditEntity = null;
    for (const key of keys) {
      if (payload?.[key]?.entity) { entityType = key; entity = payload[key].entity; break; }
    }
    if (!entity) {
      const first = Object.keys(payload)[0];
      if (first) { entityType = first; entity = payload[first]?.entity ?? payload[first] ?? null; }
    }
    const amount = typeof entity?.amount === "number" ? entity.amount : null;
    const { error } = await admin.from("razorpay_events").upsert({
      event_id: eventId,
      event_type: type,
      category: razorpayAuditCategory(type),
      account_id: event?.account_id ?? null,
      entity_type: entityType,
      entity_id: entity?.id ?? null,
      amount_paise: amount,
      currency: entity?.currency ?? null,
      status: entity?.status ?? null,
      contact: entity?.contact ?? entity?.customer_details?.contact ?? null,
      email: entity?.email ?? entity?.customer_details?.email ?? null,
      error_code: entity?.error_code ?? null,
      error_description: entity?.error_description ?? entity?.error_reason ?? null,
      notes: entity?.notes ?? null,
      payload: event,
      signature_verified: true,
      event_created_at: event?.created_at ? new Date(event.created_at * 1000).toISOString() : null,
      updated_at: new Date().toISOString(),
    }, { onConflict: "event_id", ignoreDuplicates: true });
    if (error) console.error("Razorpay event audit write failed", error.message);
  } catch (error) {
    console.error("Razorpay event audit exception", error);
  }
}

Deno.serve(async(req)=>{
 if(req.method==="OPTIONS")return new Response("ok",{headers:cors});
 if(req.method!=="POST")return json({error:"Method not allowed"},405);
 const path=new URL(req.url).pathname;
 if(path.endsWith("/webhook")){
  const testKey=Deno.env.get("RAZORPAY_KEY_ID");
  if(!isTestModeKeyId(testKey))return json({error:"Test-mode Razorpay key required; live webhook processing is disabled in this build."},503);
  const secret=Deno.env.get("RAZORPAY_WEBHOOK_SECRET");if(!secret)return json({error:"Webhook secret not configured"},503);
  const raw=await req.text(),sig=req.headers.get("x-razorpay-signature")??"";
  if(!equal(sig,await hmac(secret,raw)))return json({error:"Invalid webhook signature"},401);
  let event:any;try{event=JSON.parse(raw)}catch{return json({error:"Invalid JSON"},400)}
  const eventId=req.headers.get("x-razorpay-event-id")??event.id??null;
  if(!eventId)return json({error:"Razorpay event ID is required for safe webhook processing"},400);
  await recordRazorpayAuditEvent(event,eventId);
  if(event.event==="refund.processed" || event.event==="refund.failed"){
   const orphanRefund=event.payload?.refund?.entity;
   if(orphanRefund?.id){
    const {data:orphan,error:orphanLookupError}=await admin.from("razorpay_orphan_payment_refunds").select("id,workly_order_id").eq("provider_refund_id",orphanRefund.id).maybeSingle();
    if(orphanLookupError)return json({error:"Orphan refund lookup failed"},500);
    if(orphan){
     const orphanStatus=event.event==="refund.processed"?"processed":"failed";
     const {error:orphanUpdateError}=await admin.from("razorpay_orphan_payment_refunds").update({status:orphanStatus,failure_message:orphanRefund.error_description??null,updated_at:new Date().toISOString()}).eq("id",orphan.id);
     if(orphanUpdateError)return json({error:"Orphan refund status update failed"},500);
     if(orphanStatus==="processed"&&orphan.workly_order_id){
      const {error:orderRefundError}=await admin.from("orders").update({payment_status:"refunded"}).eq("id",orphan.workly_order_id).eq("status","cancelled");
      if(orderRefundError)return json({error:"Orphan refund confirmed but cancelled order status update failed"},500);
     }
     return json({received:true,orphan_refund:true,status:orphanStatus});
    }
   }
   const refund=event.payload?.refund?.entity;
   if(!refund?.id)return json({received:true,ignored:true});
   const {data:record,error:lookupError}=await admin.from("refund_transactions").select("id,order_id,return_request_id,order_refund_request_id,cancellation_request_id,payment_transaction_id,amount").eq("provider_refund_id",refund.id).maybeSingle();
   if(lookupError)return json({error:"Refund lookup failed"},500);
   if(!record)return json({received:true,unmatched:true});
   const status=event.event==="refund.processed"?"processed":"failed";
   const {error:updateError}=await admin.from("refund_transactions").update({status,updated_at:new Date().toISOString(),failure_message:refund.error_description??null}).eq("id",record.id);
   if(updateError)return json({error:"Refund record update failed"},500);
   if(status==="processed"){
    const {error:finalizeError}=await admin.rpc("finalize_razorpay_customer_refund",{p_refund_transaction_id:record.id});
    if(finalizeError)return json({error:"Refund finalization failed"},500);
    if(record.return_request_id){
     const {error:returnError}=await admin.from("return_requests").update({status:"refunded",updated_at:new Date().toISOString()}).eq("id",record.return_request_id);
     if(returnError)return json({error:"Return status update failed"},500);
    }
    if(record.order_refund_request_id){
     const {error:orderRefundError}=await admin.from("order_refund_requests").update({status:"paid",admin_note:"Razorpay refund processed",reviewed_at:new Date().toISOString()}).eq("id",record.order_refund_request_id);
     if(orderRefundError)return json({error:"Order refund status update failed"},500);
    }
    if(record.cancellation_request_id){
     const {error:cancelError}=await admin.from("customer_order_cancellation_requests").update({admin_note:"Razorpay refund processed"}).eq("id",record.cancellation_request_id);
     if(cancelError)return json({error:"Cancellation status update failed"},500);
     const {error:orderCancelError}=await admin.from("orders").update({status:"cancelled",payment_status:"refunded"}).eq("id",record.order_id);
     if(orderCancelError)return json({error:"Cancelled order update failed"},500);
    }
    if(record.payment_transaction_id){
     const {data:paymentTx,error:paymentError}=await admin.from("payment_transactions").select("amount").eq("id",record.payment_transaction_id).maybeSingle();
     if(paymentError)return json({error:"Payment lookup failed"},500);
     if(paymentTx){
      const {data:processedRows,error:refundSumError}=await admin.from("refund_transactions").select("amount").eq("payment_transaction_id",record.payment_transaction_id).eq("status","processed");
      if(refundSumError)return json({error:"Refund total lookup failed"},500);
      const refunded=(processedRows??[]).reduce((sum:number,row:any)=>sum+Number(row.amount),0);
      const paymentStatus=refunded>=Number(paymentTx.amount)?"refunded":"partially_refunded";
      const {error:paymentUpdateError}=await admin.from("payment_transactions").update({status:paymentStatus,updated_at:new Date().toISOString()}).eq("id",record.payment_transaction_id);
      if(paymentUpdateError)return json({error:"Payment refund status update failed"},500);
      const {error:orderPaymentUpdateError}=await admin.from("orders").update({payment_status:paymentStatus}).eq("id",record.order_id);
      if(orderPaymentUpdateError)return json({error:"Order payment refund status update failed"},500);
     }
    }
   }
   return json({received:true});
  }
  const p=event.payload?.payment?.entity;
  if(!p?.order_id||!p?.id)return json({received:true,ignored:true});
  if(["payment.authorized","payment.failed","payment.captured"].includes(String(event.event??""))){
   const {data:knownIntent,error:knownIntentError}=await admin.from("payment_transactions")
    .select("id").eq("provider","razorpay").eq("provider_order_id",p.order_id).maybeSingle();
   if(knownIntentError)return json({error:"Payment intent lookup failed"},500);
   if(knownIntent){
    if(!Number.isSafeInteger(Number(p.amount))||Number(p.amount)<=0||p.currency!=="INR")
     return json({error:"Invalid payment amount or currency"},400);
    const {data:applied,error:applyError}=await admin.rpc("apply_razorpay_payment_event",{
     p_event_id:eventId,p_event_type:String(event.event),
     p_provider_order_id:String(p.order_id),p_provider_payment_id:String(p.id),
     p_amount_paise:Number(p.amount),p_currency:String(p.currency),p_payload:event
    });
    if(applyError){console.error("Razorpay payment event processing failed",applyError.message);return json({error:"Payment event could not be committed; Razorpay may retry it"},500);}
    return json({received:true,...(applied??{})});
   }
  }
  const {data:tx,error}=await admin.from("payment_transactions").select("id,order_id,amount,status,provider_payment_id").eq("provider_order_id",p.order_id).maybeSingle();
  if(error)return json({error:"Payment lookup failed"},500);
  // A payment intent can exist even if its linked Workly order row failed to persist
  // or was removed. Treat that as orphaned, but never refund an order that exists.
  let linkedOrderExists=false;
  if(tx){
   const {data:linkedOrder,error:linkedOrderError}=await admin.from("orders").select("id,status").eq("id",tx.order_id).maybeSingle();
   if(linkedOrderError)return json({error:"Linked order reconciliation lookup failed"},500);
   // A payment captured after the order was cancelled must be refunded, not re-opened.
   linkedOrderExists=!!linkedOrder&&String(linkedOrder.status??"").toLowerCase()!=="cancelled";
  }
  if(!tx||!linkedOrderExists){
   // Only auto-refund a captured payment whose Workly order row is confirmed absent.
   // Existing orders are reconciled, never refunded (including Shiprocket booking failures).
   if(event.event!=="payment.captured")return json({received:true,unmatched:true});
   const hintedOrder=String(tx?.order_id??p.notes?.workly_order_id??p.receipt??"");
   if(!/^[0-9a-f-]{36}$/i.test(hintedOrder))return json({received:true,unmatched:true,needs_review:true});
   const {data:existingOrder,error:orderLookupError}=await admin.from("orders").select("id,customer_id,total_amount,subtotal,delivery_fee,status").eq("id",hintedOrder).maybeSingle();
   if(orderLookupError)return json({error:"Order reconciliation lookup failed"},500);
   if(existingOrder&&String(existingOrder.status??"").toLowerCase()!=="cancelled"){
    // Recover the rare case where the order row persisted but the payment-intent
    // insert failed. Match the exact captured amount before recording it as paid.
    if(tx)return json({received:true,unmatched:true,order_exists:true,needs_reconciliation:true});
    const expectedAmount=Number(existingOrder.total_amount??(Number(existingOrder.subtotal??0)+Number(existingOrder.delivery_fee??0)));
    if(!Number.isFinite(expectedAmount)||Math.round(expectedAmount*100)!==Number(p.amount))return json({received:true,order_exists:true,needs_reconciliation:true,reason:"Captured amount does not match order total"});
    const {error:reconcileInsertError}=await admin.from("payment_transactions").insert({
     order_id:existingOrder.id,customer_id:existingOrder.customer_id,provider:"razorpay",
     provider_order_id:p.order_id,provider_payment_id:p.id,amount:expectedAmount,currency:"INR",
     status:"captured",signature_verified:true,webhook_event_id:eventId,
     captured_at:new Date().toISOString()
    });
    if(reconcileInsertError){
     const {data:priorTx,error:priorTxError}=await admin.from("payment_transactions").select("id,order_id,amount").eq("provider_order_id",p.order_id).maybeSingle();
     if(priorTxError||!priorTx||priorTx.order_id!==existingOrder.id||Math.round(Number(priorTx.amount)*100)!==Number(p.amount))return json({error:"Payment intent reconciliation failed; manual review required"},500);
    }
    const {error:reconcileOrderError}=await admin.from("orders").update({payment_method:"razorpay",payment_status:"paid"}).eq("id",existingOrder.id);
    if(reconcileOrderError)return json({error:"Payment verified but order reconciliation failed"},500);
    return json({received:true,order_exists:true,payment_reconciled:true,order_id:existingOrder.id});
   }
   if(!Number.isSafeInteger(Number(p.amount))||Number(p.amount)<=0||p.currency!=="INR")return json({error:"Invalid captured amount or currency"},400);
   if(tx&&Number(p.amount)!==Math.round(Number(tx.amount)*100))return json({error:"Captured amount does not match the saved payment intent; manual reconciliation required"},409);
   const kid=Deno.env.get("RAZORPAY_KEY_ID"),keySecret=Deno.env.get("RAZORPAY_KEY_SECRET");
   if(!isTestModeKeyId(kid)||!keySecret)return json({error:"Test-mode Razorpay credentials are required."},503);
   const amount=Number(p.amount)/100;
   const {error:insertError}=await admin.from("razorpay_orphan_payment_refunds").insert({
    provider_order_id:p.order_id,provider_payment_id:p.id,workly_order_id:hintedOrder,amount,currency:"INR",status:"pending",webhook_event_id:eventId
   });
   if(insertError){
    const {data:prior,error:priorError}=await admin.from("razorpay_orphan_payment_refunds").select("id,status,provider_refund_id").eq("provider_payment_id",p.id).maybeSingle();
    if(priorError||!prior)return json({error:"Could not record orphan payment safely"},500);
    if(prior.provider_refund_id||prior.status==="processed"||prior.status==="refund_pending")return json({received:true,refund_id:prior.provider_refund_id,status:prior.status,duplicate:true});
   }
   const {data:orphan,error:orphanError}=await admin.from("razorpay_orphan_payment_refunds").select("id,status,provider_refund_id").eq("provider_payment_id",p.id).single();
   if(orphanError||!orphan)return json({error:"Orphan payment record unavailable"},500);
   if(orphan.provider_refund_id)return json({received:true,refund_id:orphan.provider_refund_id,status:orphan.status,duplicate:true});
   const refundResponse=await fetch(`https://api.razorpay.com/v1/payments/${p.id}/refund`,{
    method:"POST",headers:{Authorization:`Basic ${btoa(kid+":"+keySecret)}`,"Content-Type":"application/json","X-Refund-Idempotency":orphan.id},
    body:JSON.stringify({amount:Number(p.amount),notes:{reason:"Workly order was not created",workly_order_id:hintedOrder}})
   });
   const refundBody=await refundResponse.json();
   if(!refundResponse.ok||!refundBody.id){
    await admin.from("razorpay_orphan_payment_refunds").update({status:"failed",failure_message:refundBody.error?.description??"Razorpay refund initiation failed",updated_at:new Date().toISOString()}).eq("id",orphan.id);
    return json({error:"Automatic orphan-payment refund failed; recorded for reconciliation"},502);
   }
   const {error:saveRefundError}=await admin.from("razorpay_orphan_payment_refunds").update({status:"refund_pending",provider_refund_id:refundBody.id,updated_at:new Date().toISOString()}).eq("id",orphan.id);
   if(saveRefundError)return json({error:"Refund created but ledger update failed; reconciliation required"},500);
   return json({received:true,automatic_refund:true,refund_id:refundBody.id,status:refundBody.status??"pending"});
  }
  if(Number(p.amount)!==Math.round(Number(tx.amount)*100)||p.currency!=="INR")return json({error:"Amount/currency mismatch"},400);
  if(event.event==="payment.captured"){
   const {error:e}=await admin.from("payment_transactions").update({provider_payment_id:p.id,status:"captured",signature_verified:true,webhook_event_id:eventId,captured_at:new Date().toISOString(),updated_at:new Date().toISOString()}).eq("id",tx.id);
   if(e)return json({error:"Payment record update failed"},500);
   const {error:oe}=await admin.from("orders").update({payment_method:"razorpay",payment_status:"paid"}).eq("id",tx.order_id);
   if(oe)return json({error:"Order payment update failed"},500);
  }else if(event.event==="payment.failed"){
   // Webhook deliveries can arrive out of order. A delayed failure from an
   // earlier checkout attempt must never downgrade an already captured payment.
   if(["captured","partially_refunded","refunded"].includes(String(tx.status??"").toLowerCase()))
    return json({received:true,ignored:true,reason:"Captured payment status is immutable to delayed failure events"});
   const {error:fe}=await admin.from("payment_transactions").update({provider_payment_id:p.id,status:"failed",signature_verified:true,webhook_event_id:eventId,failure_code:p.error_code??null,failure_message:p.error_description??null,updated_at:new Date().toISOString()}).eq("id",tx.id);
   if(fe)return json({error:"Payment failure update failed"},500);
  }
  return json({received:true});
 }
 const actionBody=await req.clone().json().catch(()=>({}));
 if(actionBody?.action==="owner-wallet-balance"){
  const authorization=req.headers.get("Authorization")??"";
  if(!authorization.startsWith("Bearer "))return json({error:"Sign in required"},401);
  const caller=createClient(url,anon,{global:{headers:{Authorization:authorization}},auth:{persistSession:false}});
  const {data:userData,error:userError}=await caller.auth.getUser();
  if(userError||!userData.user)return json({error:"Invalid session"},401);
  const {data:profile,error:profileError}=await admin.from("profiles").select("role").eq("id",userData.user.id).maybeSingle();
  if(profileError||profile?.role!=="admin")return json({error:"Admin access required"},403);
  const captured=new Map<string,number>(),refunds=new Map<string,number>(),settlements=new Map<string,number>(),disputes=new Map<string,number>();
  for(let offset=0;;offset+=1000){
   const {data,error}=await admin.from("razorpay_events").select("id,event_id,event_type,entity_id,amount_paise,payload").in("event_type",["payment.captured","refund.created","refund.processed","settlement.processed","payment.dispute.created","payment.dispute.lost","payment.dispute.won","payment.dispute.closed"]).order("created_at",{ascending:true}).range(offset,offset+999);
   if(error)return json({error:"Could not calculate Razorpay wallet balance"},500);
   for(const row of data??[]){
    const payload=row.payload?.payload??row.payload??{};
    if(row.event_type==="payment.captured"){
     const entity=payload?.payment?.entity,id=String(entity?.id||row.entity_id||row.event_id||row.id);
     captured.set(id,Math.max(captured.get(id)||0,Number(row.amount_paise??entity?.amount??0)));
    }else if(row.event_type.startsWith("refund.")){
     const entity=payload?.refund?.entity;if(entity?.status==="failed")continue;
     const id=String(entity?.id||row.entity_id||row.event_id||row.id);
     if(row.event_type==="refund.failed"||entity?.status==="failed")refunds.delete(id);
     else refunds.set(id,Number(row.amount_paise??entity?.amount??0));
    }else if(row.event_type.startsWith("payment.dispute.")){
     const entity=payload?.dispute?.entity,id=String(entity?.id||row.entity_id||row.event_id||row.id);
     const amount=Number(row.amount_paise??entity?.amount??0);
     disputes.set(id,(row.event_type==="payment.dispute.won"||row.event_type==="payment.dispute.closed")?-amount:amount);
    }else{
     const entity=payload?.settlement?.entity,id=String(entity?.id||row.entity_id||row.event_id||row.id);
     settlements.set(id,Math.max(settlements.get(id)||0,Number(row.amount_paise??entity?.amount??0)));
    }
   }
   if((data?.length||0)<1000)break;
  }
  const sum=(m:Map<string,number>)=>Array.from(m.values()).reduce((a,b)=>a+b,0);
  const capturedPaise=sum(captured),refundedPaise=sum(refunds),settledPaise=sum(settlements),disputedPaise=sum(disputes);
  return json({balance_paise:capturedPaise-refundedPaise-settledPaise-disputedPaise,captured_paise:capturedPaise,refunded_paise:refundedPaise,settled_paise:settledPaise,disputed_paise:disputedPaise,currency:"INR"});
 }
 if(path.endsWith("/create-refund") || new URL(req.url).searchParams.get("action")==="create-refund" || req.headers.get("x-action")==="create-refund" || actionBody?.action==="create-refund"){
  const auth=req.headers.get("authorization")??"",token=auth.replace(/^Bearer\s+/i,"");
  if(!token||token===auth)return json({error:"Authentication required"},401);
  const isInternalService=token===service;
  let user:any=null;
  let isAdmin=isInternalService;
  if(!isInternalService){
   const client=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${token}`}},auth:{persistSession:false}});
   const {data:userData,error:userError}=await client.auth.getUser(token);
   if(userError||!userData.user)return json({error:"Invalid session"},401);
   user=userData.user;
   const {data:limitRows,error:limitError}=await admin.rpc("consume_api_rate_limit",{p_subject_id:user.id,p_scope:"razorpay-refund",p_limit:5,p_window_seconds:60});
   if(limitError){console.error("Razorpay rate limit check failed",limitError);return json({error:"Payment protection temporarily unavailable. Please retry shortly."},503);}
   const limitRow=Array.isArray(limitRows)?limitRows[0]:limitRows;
   if(!limitRow?.allowed)return new Response(JSON.stringify({error:"Too many payment requests. Please wait before trying again.",retry_after_seconds:limitRow?.retry_after_seconds??60}),{status:429,headers:{...cors,"Content-Type":"application/json","Retry-After":String(limitRow?.retry_after_seconds??60)}});
   const {data:profile}=await admin.from("profiles").select("role").eq("id",user.id).maybeSingle();
   isAdmin=profile?.role==="admin";
  }
  let input:any;try{input=await req.json()}catch{return json({error:"Invalid JSON"},400)}
  const returnId=String(input.return_request_id??""),orderRefundId=String(input.order_refund_request_id??""),cancellationId=String(input.cancellation_request_id??"");
  const targetCount=[returnId,orderRefundId,cancellationId].filter(v=>v.length>0).length;
  if(targetCount!==1)return json({error:"Provide exactly one refund request ID"},400);
  if(!isAdmin&&(returnId||(!orderRefundId&&!cancellationId)))return json({error:"Customer access is limited to their own refund request"},403);
  const validId=(v:string)=>/^[0-9a-f-]{36}$/i.test(v);
  if(![returnId,orderRefundId,cancellationId].filter(Boolean).every(validId))return json({error:"Invalid request ID"},400);
  let orderId="",amount=0,productAmount=0,deliveryRefundAmount=0,reversePickupDeduction=0,refundPolicySnapshot:any=null,returnRequestId:string|null=null,orderRequestId:string|null=null,cancelRequestId:string|null=null,returnType="";
  if(returnId){
   const {data:rr,error:rrError}=await admin.from("return_requests").select("id,order_id,status,reason,description,return_type").eq("id",returnId).maybeSingle();
   if(rrError||!rr||!["picked_up","in_transit","received","refund_pending"].includes(String(rr.status||"").toLowerCase()))return json({error:"Refund is blocked until the courier confirms that the return parcel has been handed over"},409);
   returnType=String(input.return_type??rr.return_type??"").toLowerCase();
   if(!["customer_changed_mind","seller_fault"].includes(returnType))return json({error:"Admin must select a valid return reason category"},422);
   const productBase=Number(input.amount);
   if(!Number.isFinite(productBase)||productBase<=0)return json({error:"Enter a valid product refund amount"},400);
   const {data:settings,error:settingsError}=await admin.from("refund_product_settings").select("*").eq("id",1).single();
   if(settingsError||!settings||settings.is_enabled!==true)return json({error:"Refund Product rules are unavailable or disabled"},503);
   const {data:order,error:orderError}=await admin.from("orders").select("id,total_amount,subtotal,delivery_fee,payment_method,payment_status").eq("id",rr.order_id).maybeSingle();
   if(orderError||!order)return json({error:"Order details unavailable for refund calculation"},500);
   const {data:reverseRows,error:reverseError}=await admin.from("shiprocket_return_shipments").select("reverse_charge,charge_source,charge_invoice_ref,current_status").eq("return_request_id",returnId).not("reverse_charge","is",null);
   if(reverseError)return json({error:"Could not verify reverse pickup charge"},500);
   const verifiedRows=(reverseRows??[]).filter((x:any)=>{const status=String(x.current_status??"").toLowerCase();const handedOver=/picked.?up|pickup completed|in transit|received by courier|shipment collected|reached origin/.test(status)||["delivered","delivery completed","successfully delivered"].includes(status);const invoice=x.charge_source==="shiprocket_invoice_verified"&&String(x.charge_invoice_ref??"").trim()!=="";const confirmedQuote=x.charge_source==="shiprocket_serviceability_booking_quote";return handedOver&&(invoice||confirmedQuote)&&Number.isFinite(Number(x.reverse_charge))&&Number(x.reverse_charge)>=0;});
   const actualReverseCharge=verifiedRows.reduce((sum:number,x:any)=>sum+Number(x.reverse_charge),0);
   const reverseChargeIsVerified=verifiedRows.some((x:any)=>x.charge_source==="shiprocket_invoice_verified"&&String(x.charge_invoice_ref??"").trim()!=="");
   const deliveryFee=Math.max(0,Number(order.delivery_fee??0));
   const refundDelivery=returnType==="seller_fault"
     ? settings.refund_original_delivery_on_seller_fault===true
     : settings.refund_original_delivery_on_customer_change_mind===true;
   deliveryRefundAmount=refundDelivery?deliveryFee:0;
   const {data:sharedCost,error:sharedCostError}=await admin.from("shared_delivery_cost_settings").select("customer_percent,seller_percent,workly_mart_percent,is_enabled,updated_at").eq("id",1).single();
   if(sharedCostError||!sharedCost||sharedCost.is_enabled!==true)return json({error:"Shared Cost Settings are unavailable or disabled"},503);
   if(Math.abs(Number(sharedCost.customer_percent)+Number(sharedCost.seller_percent)+Number(sharedCost.workly_mart_percent)-100)>0.001)return json({error:"Shared Cost percentages must total exactly 100%"},503);
   if(verifiedRows.length>0)
     reversePickupDeduction=Math.round(actualReverseCharge*Number(sharedCost.customer_percent)/100*100)/100;
   const sellerReverseShare=Math.round(actualReverseCharge*Number(sharedCost.seller_percent)/100*100)/100;
   const worklyReverseShare=Math.round(actualReverseCharge*Number(sharedCost.workly_mart_percent)/100*100)/100;
   amount=Math.max(0,Math.round((productBase+deliveryRefundAmount-reversePickupDeduction)*100)/100);
   if(amount<=0)return json({error:"Calculated refund is zero or negative; review the verified reverse charge and Shared Cost Settings"},409);
   productAmount=productBase;
   refundPolicySnapshot={return_type:returnType,product_amount:productAmount,delivery_refund_amount:deliveryRefundAmount,reverse_pickup_confirmed_charge:actualReverseCharge,reverse_pickup_invoice_verified:reverseChargeIsVerified,reverse_pickup_charge_basis:reverseChargeIsVerified?"verified_carrier_invoice":"confirmed_booking_quote_pending_invoice",reverse_pickup_deduction:reversePickupDeduction,reverse_pickup_customer_share:reversePickupDeduction,reverse_pickup_seller_share:sellerReverseShare,reverse_pickup_workly_mart_share:worklyReverseShare,refund_charge_split:{customer_percent:Number(sharedCost.customer_percent),seller_percent:Number(sharedCost.seller_percent),workly_mart_percent:Number(sharedCost.workly_mart_percent)},shared_cost_settings_updated_at:sharedCost.updated_at,settings_id:settings.id,settings_updated_at:settings.updated_at};
   orderId=rr.order_id;returnRequestId=rr.id;
  }else if(orderRefundId){
   const {data:rr,error:rrError}=await admin.from("order_refund_requests").select("id,order_id,customer_id,status,requested_amount,created_at").eq("id",orderRefundId).maybeSingle();
   if(rrError||!rr)return json({error:"Refund request not found"},404);
   if(!isAdmin&&rr.customer_id!==user.id)return json({error:"This refund request does not belong to you"},403);
   if(!["refund_pending","picked_up"].includes(String(rr.status||"").toLowerCase()))return json({error:"Refund request is not ready for courier-handover refund"},409);
   const {data:ord,error:ordError}=await admin.from("orders").select("id,customer_id,status,total_amount,subtotal,delivery_fee,payment_method,payment_status").eq("id",rr.order_id).maybeSingle();
   if(ordError||!ord)return json({error:"Order details unavailable"},500);
   if(!isAdmin&&ord.customer_id!==user.id)return json({error:"This order does not belong to you"},403);
   const {data:forwardShipments,error:forwardError}=await admin.from("shiprocket_shipments").select("delivered_at").eq("order_id",rr.order_id).not("delivered_at","is",null).order("delivered_at",{ascending:false}).limit(1);
   if(forwardError)return json({error:"Could not verify delivery time"},500);
   const deliveredAt=forwardShipments?.[0]?.delivered_at?new Date(forwardShipments[0].delivered_at).getTime():0;
   const requestedAt=rr.created_at?new Date(rr.created_at).getTime():0;
   if(String(ord.status||"").toLowerCase()!=="delivered"||!deliveredAt||!requestedAt||requestedAt>deliveredAt+24*60*60*1000)return json({error:"Refund request must be created within 24 hours of verified delivery"},409);
   if(String(ord.payment_method||"").toLowerCase()!=="razorpay"||!["paid","captured","completed","success"].includes(String(ord.payment_status||"").toLowerCase()))return json({error:"Only captured Razorpay orders can use automatic refund"},409);
   const {data:reverseRows,error:reverseError}=await admin.from("shiprocket_return_shipments").select("reverse_charge,charge_source,charge_invoice_ref,current_status").eq("order_id",rr.order_id).not("reverse_charge","is",null);
   if(reverseError)return json({error:"Could not verify reverse courier charge"},500);
   const handedRows=(reverseRows??[]).filter((x:any)=>/picked.?up|pickup completed|in transit|received by courier|shipment collected|reached origin|delivered/.test(String(x.current_status||"").toLowerCase()));
   if(handedRows.length===0)return json({error:"Refund is blocked until the reverse parcel is handed over to the courier"},409);
   const verifiedRows=handedRows.filter((x:any)=>(x.charge_source==="shiprocket_invoice_verified"&&String(x.charge_invoice_ref??"").trim()!=="")||x.charge_source==="shiprocket_serviceability_booking_quote");
   if(verifiedRows.length===0)return json({error:"Reverse courier charge is not confirmed yet; refund is held for charge verification"},409);
   const actualReverseCharge=verifiedRows.reduce((sum:number,x:any)=>sum+Math.max(0,Number(x.reverse_charge)||0),0);
   const {data:sharedCost,error:sharedCostError}=await admin.from("shared_delivery_cost_settings").select("customer_percent,seller_percent,workly_mart_percent,is_enabled,updated_at").eq("id",1).single();
   if(sharedCostError||!sharedCost||sharedCost.is_enabled!==true)return json({error:"Shared Cost Settings are unavailable or disabled"},503);
   if(Math.abs(Number(sharedCost.customer_percent)+Number(sharedCost.seller_percent)+Number(sharedCost.workly_mart_percent)-100)>0.001)return json({error:"Shared Cost percentages must total exactly 100%"},503);
   const originalDeliveryFee=Math.max(0,Number(ord.delivery_fee??0));
   const paidOrderTotal=Math.max(0,Number(ord.total_amount??(Number(ord.subtotal??0)+originalDeliveryFee)));
   productAmount=Math.max(0,Math.round((paidOrderTotal-originalDeliveryFee)*100)/100);
   // Customer bears the configured percentage of the confirmed reverse courier charge.
   // The original checkout delivery fee is not used as the reverse-refund deduction.
   reversePickupDeduction=Math.round(actualReverseCharge*Number(sharedCost.customer_percent)/100*100)/100;
   amount=Math.max(0,Math.round((productAmount-reversePickupDeduction)*100)/100);
   if(amount<=0)return json({error:"Calculated refund is zero or negative; admin reconciliation required"},409);
   const sellerReverseShare=Math.round(actualReverseCharge*Number(sharedCost.seller_percent)/100*100)/100;
   const worklyReverseShare=Math.round(actualReverseCharge*Number(sharedCost.workly_mart_percent)/100*100)/100;
   deliveryRefundAmount=0;
   refundPolicySnapshot={refund_type:"order_refund_after_reverse_courier_handover",product_amount:productAmount,original_delivery_fee_paid:originalDeliveryFee,delivery_refund_amount:0,reverse_pickup_confirmed_charge:actualReverseCharge,reverse_pickup_deduction:reversePickupDeduction,customer_refund_charge_basis:"confirmed_reverse_courier_charge_times_customer_percent",reverse_pickup_customer_share:reversePickupDeduction,reverse_pickup_seller_share:sellerReverseShare,reverse_pickup_workly_mart_share:worklyReverseShare,refund_charge_split:{customer_percent:Number(sharedCost.customer_percent),seller_percent:Number(sharedCost.seller_percent),workly_mart_percent:Number(sharedCost.workly_mart_percent)},shared_cost_settings_updated_at:sharedCost.updated_at};
   orderId=rr.order_id;orderRequestId=rr.id;
  }else{
   const {data:cr,error:crError}=await admin.from("customer_order_cancellation_requests").select("id,order_id,customer_id,status").eq("id",cancellationId).maybeSingle();
   if(crError||!cr||cr.status!=="approved")return json({error:"Cancellation request is not ready for refund"},409);
   orderId=cr.order_id;cancelRequestId=cr.id;
   const {data:o,error:oError}=await admin.from("orders").select("id,customer_id,status,payment_method,payment_status,total_amount,subtotal,delivery_fee").eq("id",orderId).maybeSingle();
   if(oError||!o)return json({error:"Cancelled order not found"},404);
   if(!isAdmin&&(o.customer_id!==user.id||o.status!=="cancelled"))return json({error:"This cancellation does not belong to you or is not cancelled"},403);
   if(String(o.payment_method||"").toLowerCase()!=="razorpay"||!["paid","captured","completed","success"].includes(String(o.payment_status||"").toLowerCase()))return json({error:"Only captured Razorpay payments can be refunded. COD orders do not require a payment refund."},409);
   const {data:shipments,error:shipmentError}=await admin.from("shiprocket_shipments").select("current_status").eq("order_id",orderId);
   if(shipmentError)return json({error:"Could not verify shipment handover status"},500);
   const handedOver=(shipments??[]).some((s:any)=>/picked.?up|pickup completed|in transit|shipment collected|shipped/i.test(String(s.current_status??"")));
   if(handedOver)return json({error:"This order has already been handed to the courier. Use the product return / reverse pickup refund flow instead of cancellation."},409);
   const productBase=Math.max(0,Number(o.subtotal??0));
   const deliveryFee=Math.max(0,Number(o.delivery_fee??0));
   amount=Math.max(0,Math.round(Number(o.total_amount??(productBase+deliveryFee))*100)/100);
   if(amount<=0)return json({error:"Captured order total is not valid for a full cancellation refund."},409);
   productAmount=productBase;
   deliveryRefundAmount=deliveryFee;
   reversePickupDeduction=0;
   refundPolicySnapshot={refund_type:"pre_handover_customer_cancellation",product_amount:productBase,delivery_refund_amount:deliveryFee,reverse_pickup_actual_charge:0,reverse_pickup_verified:false,reverse_pickup_deduction:0,reverse_pickup_customer_share:0,reverse_pickup_seller_share:0,reverse_pickup_workly_mart_share:0,delivery_fee_refunded:true,calculation:"full captured customer order total refunded because cancellation occurred before courier handover"};
  }
  if(!Number.isFinite(amount)||amount<=0)return json({error:"Valid refund amount required"},400);
  const {data:tx}=await admin.from("payment_transactions").select("id,amount,provider_payment_id,status").eq("order_id",orderId).in("status",["captured","partially_refunded"]).order("created_at",{ascending:false}).limit(1).maybeSingle();
  if(!tx?.provider_payment_id)return json({error:"No captured Razorpay payment found"},409);
  const requestColumn=returnRequestId?"return_request_id":orderRequestId?"order_refund_request_id":"cancellation_request_id";
  const requestValue=returnRequestId??orderRequestId??cancelRequestId;
  const {data:existingRefund,error:existingError}=await admin.from("refund_transactions").select("id,amount,status,provider_refund_id").eq(requestColumn,requestValue).in("status",["pending","processed"]).maybeSingle();
  if(existingError)return json({error:"Existing refund lookup failed"},500);
  if(existingRefund?.status==="processed")return json({refund_id:existingRefund.provider_refund_id,status:"processed",already_processed:true});
  if(existingRefund?.provider_refund_id)return json({refund_id:existingRefund.provider_refund_id,status:"pending",already_started:true});
  const {data:prior}=await admin.from("refund_transactions").select("amount,status").eq("payment_transaction_id",tx.id).in("status",["pending","processed"]);
  const already=(prior??[]).reduce((sum:any,row:any)=>sum+Number(row.amount),0);
  if(!existingRefund&&amount+already>Number(tx.amount))return json({error:"Refund exceeds remaining captured amount"},400);
  if(existingRefund&&Number(existingRefund.amount)!==amount)return json({error:"An existing refund request has a different amount; admin reconciliation required"},409);
  const kid=Deno.env.get("RAZORPAY_KEY_ID"),secret=Deno.env.get("RAZORPAY_KEY_SECRET");
  if(!isTestModeKeyId(kid)||!secret)return json({error:"Test-mode Razorpay credentials are required."},503);
  let refundRow=existingRefund;
  if(!refundRow){
   const {data:inserted,error:insertError}=await admin.from("refund_transactions").insert({
    order_id:orderId,return_request_id:returnRequestId,order_refund_request_id:orderRequestId,cancellation_request_id:cancelRequestId,payment_transaction_id:tx.id,provider:"razorpay",amount,status:"pending",
    product_amount:(returnRequestId||orderRequestId||cancelRequestId)?productAmount:null,delivery_refund_amount:(returnRequestId||orderRequestId||cancelRequestId)?deliveryRefundAmount:null,
    reverse_pickup_deduction:(returnRequestId||orderRequestId||cancelRequestId)?reversePickupDeduction:null,policy_snapshot:(returnRequestId||orderRequestId||cancelRequestId)?refundPolicySnapshot:null
   }).select("id,amount,status,provider_refund_id").single();
   if(insertError)return json({error:"Could not create refund record"},500);
   refundRow=inserted;
  }
  // Verify the captured payment and existing refunds with Razorpay before creating another refund.
  const authHeader=`Basic ${btoa(kid+":"+secret)}`;
  const paymentCheck=await fetch(`https://api.razorpay.com/v1/payments/${encodeURIComponent(tx.provider_payment_id)}`,{headers:{Authorization:authHeader}});
  const paymentState=await paymentCheck.json().catch(()=>({}));
  if(!paymentCheck.ok||paymentState.id!==tx.provider_payment_id||paymentState.currency!=="INR"||!["captured","partially_refunded"].includes(String(paymentState.status||""))){
   return json({error:"Razorpay payment verification failed; refund was not sent",gateway_error:paymentState.error?.description??null},409);
  }
  if(Number(paymentState.amount)!==Math.round(Number(tx.amount)*100))return json({error:"Razorpay captured amount does not match the Workly payment record"},409);
  // Razorpay returns a paginated refund list (10 by default, up to 100 per page).
  // Read every page before calculating the remaining refundable amount or reconciling
  // an earlier request; otherwise older refunds can be omitted from the safety check.
  const allRefundItems:any[]=[];
  let refundSkip=0;
  let refundPages=0;
  while(true){
   const refundsCheck=await fetch(`https://api.razorpay.com/v1/payments/${encodeURIComponent(tx.provider_payment_id)}/refunds?count=100&skip=${refundSkip}`,{headers:{Authorization:authHeader}});
   const refundsState=await refundsCheck.json().catch(()=>({}));
   if(!refundsCheck.ok||!Array.isArray(refundsState.items))return json({error:"Could not verify all existing Razorpay refunds; no new refund was sent",gateway_error:refundsState.error?.description??null},502);
   allRefundItems.push(...refundsState.items);
   if(refundsState.items.length<100)break;
   refundSkip+=refundsState.items.length;
   refundPages++;
   if(refundPages>=99)return json({error:"Razorpay refund history exceeded the safe reconciliation page limit; manual review required"},503);
  }
  const alreadyRefundedPaise=allRefundItems.filter((x:any)=>x.status!=="failed").reduce((sum:number,x:any)=>sum+Number(x.amount||0),0);
  const refundPaise=Math.round(amount*100);
  if(alreadyRefundedPaise+refundPaise>Number(paymentState.amount))return json({error:"Refund would exceed the remaining captured amount; admin reconciliation required"},409);
  const matchingRefund=allRefundItems.find((x:any)=>x.notes?.workly_refund_transaction_id===refundRow.id);
  if(matchingRefund?.id){
   const {error:matchSaveError}=await admin.from("refund_transactions").update({provider_refund_id:matchingRefund.id,status:matchingRefund.status==="failed"?"failed":"pending",failure_message:matchingRefund.error_description??null,updated_at:new Date().toISOString()}).eq("id",refundRow.id);
   if(matchSaveError)return json({error:"Existing Razorpay refund found but Workly ledger reconciliation failed"},500);
   return json({refund_id:matchingRefund.id,status:matchingRefund.status,already_started:true});
  }
  const response=await fetch(`https://api.razorpay.com/v1/payments/${tx.provider_payment_id}/refund`,{
   method:"POST",headers:{Authorization:authHeader,"Content-Type":"application/json","X-Refund-Idempotency":refundRow.id},
   body:JSON.stringify({amount:refundPaise,notes:{workly_refund_transaction_id:refundRow.id,workly_order_id:orderId,workly_return_request_id:returnId||"none"}})
  });
  const gateway=await response.json();
  if(!response.ok||!gateway.id){
   await admin.from("refund_transactions").update({status:"failed",failure_message:gateway.error?.description??"Gateway refund failed",updated_at:new Date().toISOString()}).eq("id",refundRow.id);
   return json({error:"Razorpay refund failed"},502);
  }
  await admin.from("refund_transactions").update({provider_refund_id:gateway.id,updated_at:new Date().toISOString()}).eq("id",refundRow.id);
  if(returnRequestId)await admin.from("return_requests").update({status:"refund_pending",refund_product_amount:productAmount,refund_delivery_amount:deliveryRefundAmount,reverse_pickup_deduction:reversePickupDeduction,refund_final_amount:amount,refund_policy_snapshot:refundPolicySnapshot,return_type:returnType,updated_at:new Date().toISOString()}).eq("id",returnRequestId);
  if(orderRequestId)await admin.from("order_refund_requests").update({status:"refund_pending",admin_note:"Razorpay refund initiated",reviewed_at:new Date().toISOString()}).eq("id",orderRequestId);
  if(cancelRequestId)await admin.from("customer_order_cancellation_requests").update({admin_note:"Razorpay refund initiated. Product subtotal less verified actual reverse pickup charge; original delivery fee is not refunded."}).eq("id",cancelRequestId);
  return json({refund_id:gateway.id,status:gateway.status??"pending",refund_amount:amount,product_amount:(returnRequestId||orderRequestId||cancelRequestId)?productAmount:null,delivery_refund_amount:(returnRequestId||orderRequestId||cancelRequestId)?deliveryRefundAmount:null,reverse_pickup_deduction:(returnRequestId||orderRequestId||cancelRequestId)?reversePickupDeduction:null});
 }
 if(path.endsWith("/payment-status") || new URL(req.url).searchParams.get("action")==="payment-status"){
  const auth=req.headers.get("authorization")??"",token=auth.replace(/^Bearer\\s+/i,"");
  if(!token||token===auth)return json({error:"Authentication required"},401);
  const caller=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${token}`}},auth:{persistSession:false}});
  const {data:userData,error:userError}=await caller.auth.getUser(token);
  if(userError||!userData.user)return json({error:"Invalid session"},401);
  const kid=Deno.env.get("RAZORPAY_KEY_ID"),secret=Deno.env.get("RAZORPAY_KEY_SECRET");
  if(!isTestModeKeyId(kid)||!secret)return json({error:"Test-mode Razorpay credentials are required."},503);
  let input:any;try{input=await req.json()}catch{return json({error:"Invalid JSON"},400)}
  const orderId=String(input.order_id??""),key=input.idempotency_key;
  if(!/^[0-9a-f-]{36}$/i.test(orderId)||!isUuid(key))return json({error:"Order ID and payment idempotency key are required"},422);
  const {data:order,error:orderError}=await admin.from("orders")
   .select("id,customer_id,payment_status,payment_idempotency_key,payment_intent_result,payment_intent_amount_paise,payment_intent_receipt,payment_intent_attempt_number")
   .eq("id",orderId).eq("customer_id",userData.user.id).maybeSingle();
  if(orderError||!order)return json({error:"Order not found"},404);
  if(order.payment_idempotency_key!==key)return json({error:"Payment key does not match this order"},409);
  if(["paid","refunded","partially_refunded"].includes(String(order.payment_status??"").toLowerCase()))
   return json({status:"paid",paid:true,order_id:orderId});
  let providerOrderId=String(order.payment_intent_result?.razorpay_order_id??"");
  const authHeader="Basic "+btoa(kid+":"+secret);
  if(!providerOrderId){
   // Recover a provider order created before the app lost its HTTP response.
   const receipt=String(order.payment_intent_receipt??razorpayReceiptFromKey(key,Number(order.payment_intent_attempt_number??1)));
   try{
    const lookup=await fetch("https://api.razorpay.com/v1/orders?receipt="+encodeURIComponent(receipt)+"&count=1",{headers:{Authorization:authHeader}});
    const lookupBody=await lookup.json().catch(()=>({}));
    const recovered=Array.isArray(lookupBody.items)?lookupBody.items.find((item:any)=>item.receipt===receipt):null;
    if(recovered&&recovered.id&&Number(recovered.amount)===Number(order.payment_intent_amount_paise)&&recovered.currency==="INR"){
     providerOrderId=String(recovered.id);
     const {data:txExisting}=await admin.from("payment_transactions").select("id,provider_order_id").eq("provider","razorpay").eq("order_id",orderId).in("status",["created","authorized","captured","partially_refunded","refunded"]).order("created_at",{ascending:false}).limit(1).maybeSingle();
     if(!txExisting){
      const {error:insertError}=await admin.from("payment_transactions").insert({
       order_id:orderId,customer_id:userData.user.id,provider:"razorpay",provider_order_id:providerOrderId,
       amount:Number(order.payment_intent_amount_paise)/100,currency:"INR",status:"created"
      });
      if(insertError)return json({status:"checking",checking:true,message:"Provider order was found. Workly Mart is repairing its payment record; do not pay again."},202);
     }else if(txExisting.provider_order_id!==providerOrderId){
      return json({error:"A different provider order is already linked. Manual reconciliation required; do not pay again."},409);
     }
     const recoveredResult={razorpay_order_id:providerOrderId,amount:Number(order.payment_intent_amount_paise),currency:"INR",receipt,provider_status:String(recovered.status??"created")};
     const {error:saveError}=await admin.rpc("save_razorpay_payment_intent_result",{
      p_order_id:orderId,p_user_id:userData.user.id,p_idempotency_key:key,p_provider_order_id:providerOrderId,p_result:recoveredResult
     });
     if(saveError)return json({status:"checking",checking:true,message:"Provider order was found and is being reconciled. Do not pay again."},202);
    }
   }catch(_){}
  }
  if(!providerOrderId){
   await admin.rpc("mark_razorpay_payment_checking",{p_order_id:orderId,p_user_id:userData.user.id,p_idempotency_key:key});
   return json({status:"checking",checking:true,message:"Payment order is still being recovered. Do not pay again."},202);
  }
  try{
   const orderResponse=await fetch("https://api.razorpay.com/v1/orders/"+encodeURIComponent(providerOrderId),{headers:{Authorization:authHeader}});
   const providerOrder=await orderResponse.json().catch(()=>({}));
   if(!orderResponse.ok||providerOrder.id!==providerOrderId||Number(providerOrder.amount)!==Number(order.payment_intent_amount_paise)||providerOrder.currency!=="INR"){
    await admin.rpc("mark_razorpay_payment_checking",{p_order_id:orderId,p_user_id:userData.user.id,p_idempotency_key:key});
    return json({status:"checking",checking:true,message:"Razorpay status could not yet be verified. Do not pay again."},202);
   }
   const allProviderPayments:any[]=[];
    for(let skip=0;skip<1000;skip+=100){
     const paymentsResponse=await fetch("https://api.razorpay.com/v1/orders/"+encodeURIComponent(providerOrderId)+"/payments?count=100&skip="+skip,{headers:{Authorization:authHeader}});
     const page=await paymentsResponse.json().catch(()=>({}));
     if(!paymentsResponse.ok||!Array.isArray(page.items)){
      await admin.rpc("mark_razorpay_payment_checking",{p_order_id:orderId,p_user_id:userData.user.id,p_idempotency_key:key});
      return json({status:"checking",checking:true,message:"Razorpay payment status is temporarily unavailable. Do not pay again."},202);
     }
     allProviderPayments.push(...page.items);
     if(page.items.length<100)break;
     if(skip>=900)return json({status:"checking",checking:true,message:"Razorpay returned too many payment attempts to verify safely. Do not pay again; support review is required."},202);
    }
    const paymentsBody={items:allProviderPayments};
    const captured=paymentsBody.items.find((p:any)=>p.status==="captured"&&p.order_id===providerOrderId&&p.currency==="INR"&&Number(p.amount)===Number(order.payment_intent_amount_paise));
   if(captured){
    const {error:applyError}=await admin.rpc("apply_razorpay_payment_event",{
     p_event_id:"status-check:"+captured.id,p_event_type:"payment.captured",p_provider_order_id:providerOrderId,
     p_provider_payment_id:String(captured.id),p_amount_paise:Number(captured.amount),p_currency:"INR",
     p_payload:{source:"payment_status_reconciliation",payment_id:captured.id,order_id:providerOrderId}
    });
    if(applyError)return json({status:"checking",checking:true,message:"Razorpay confirms payment, and Workly Mart is reconciling the order. Do not pay again."},202);
    return json({status:"paid",paid:true,order_id:orderId,payment_id:captured.id});
   }
   const authorized=paymentsBody.items.find((p:any)=>p.status==="authorized"&&p.order_id===providerOrderId);
   if(authorized){
    await admin.rpc("mark_razorpay_payment_checking",{p_order_id:orderId,p_user_id:userData.user.id,p_idempotency_key:key});
    return json({status:"checking",checking:true,message:"A payment is authorized and still being confirmed. Do not pay again."},202);
   }
   const failed=paymentsBody.items.filter((p:any)=>p.status==="failed");
   if(failed.length>0&&failed.length===paymentsBody.items.length){
    const latestFailed=failed[failed.length-1];
    const {error:failedTxError}=await admin.from("payment_transactions").update({
     status:"failed",provider_payment_id:latestFailed?.id??null,
     failure_code:latestFailed?.error_code??null,failure_message:latestFailed?.error_description??null,
     updated_at:new Date().toISOString()
    }).eq("provider","razorpay").eq("provider_order_id",providerOrderId);
    if(failedTxError)return json({status:"checking",checking:true,message:"Razorpay confirms failure, but Workly Mart is saving the result. Do not pay again yet."},202);
    const {error:failedOrderError}=await admin.from("orders").update({
     payment_status:"failed",payment_intent_status:"failed"
    }).eq("id",orderId).neq("payment_status","paid");
    if(failedOrderError)return json({status:"checking",checking:true,message:"Razorpay confirms failure, but Workly Mart is saving the result. Do not pay again yet."},202);
    return json({status:"failed",can_retry:true,order_id:orderId,message:"Razorpay confirms this attempt failed. You can retry; Workly Mart will create a new provider attempt using the same purchase key."});
   }
   if(paymentsBody.items.length===0&&providerOrder.status==="created"){
    return json({status:"ready",can_retry:true,order_id:orderId,message:"No payment attempt has reached Razorpay. Retry using this same purchase key; the same provider receipt is reused."});
   }
   return json({status:"pending",can_retry:false,order_id:orderId,message:"A payment attempt is still unresolved. Do not pay again."});
  }catch(_){
   await admin.rpc("mark_razorpay_payment_checking",{p_order_id:orderId,p_user_id:userData.user.id,p_idempotency_key:key});
   return json({status:"checking",checking:true,message:"Network status is uncertain. Do not pay again; Workly Mart will check again."},202);
  }
 }
 if(path.endsWith("/verify-payment") || new URL(req.url).searchParams.get("action")==="verify-payment"){
  const auth=req.headers.get("authorization")??"",token=auth.replace(/^Bearer\s+/i,"");
  if(!token||token===auth)return json({error:"Authentication required"},401);
  const client=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${token}`}},auth:{persistSession:false}});
  const {data:u,error:ue}=await client.auth.getUser(token);
  if(ue||!u.user)return json({error:"Invalid session"},401);
  const {data:limitRows,error:limitError}=await admin.rpc("consume_api_rate_limit",{p_subject_id:u.user.id,p_scope:"razorpay-verify",p_limit:12,p_window_seconds:60});
  if(limitError){console.error("Razorpay rate limit check failed",limitError);return json({error:"Payment protection temporarily unavailable. Please retry shortly."},503);}
  const limitRow=Array.isArray(limitRows)?limitRows[0]:limitRows;
  if(!limitRow?.allowed)return new Response(JSON.stringify({error:"Too many payment requests. Please wait before trying again.",retry_after_seconds:limitRow?.retry_after_seconds??60}),{status:429,headers:{...cors,"Content-Type":"application/json","Retry-After":String(limitRow?.retry_after_seconds??60)}});
  let body:any;try{body=await req.json()}catch{return json({error:"Invalid JSON"},400)}
  const orderId=String(body.razorpay_order_id??""),paymentId=String(body.razorpay_payment_id??""),signature=String(body.razorpay_signature??"");
  if(!orderId||!paymentId||!signature)return json({error:"Payment verification fields are required"},422);
  const kid=Deno.env.get("RAZORPAY_KEY_ID"),secret=Deno.env.get("RAZORPAY_KEY_SECRET");
  if(!isTestModeKeyId(kid)||!secret)return json({error:"Test-mode Razorpay credentials are required. Live-mode payment operations are disabled in this build."},503);
  const expected=await hmac(secret,orderId+"|"+paymentId);
  if(!equal(signature,expected))return json({error:"Invalid Razorpay payment signature"},401);
  const {data:tx,error:txError}=await admin.from("payment_transactions")
    .select("id,order_id,customer_id,provider_order_id,provider_payment_id,amount,currency,status")
    .eq("provider","razorpay").eq("provider_order_id",orderId).maybeSingle();
  if(txError)return json({error:"Payment intent lookup failed"},500);
  if(!tx||tx.customer_id!==u.user.id)return json({error:"Payment intent not found for this customer"},404);
  if(tx.status==="captured"){
    if(tx.provider_payment_id!==paymentId)return json({error:"This order already has a different captured payment. Contact Workly Mart support; do not pay again."},409);
    const {error:reconcileError}=await admin.rpc("apply_razorpay_payment_event",{
      p_event_id:"verify:"+paymentId,p_event_type:"payment.captured",p_provider_order_id:orderId,
      p_provider_payment_id:paymentId,p_amount_paise:Math.round(Number(tx.amount)*100),p_currency:"INR",
      p_payload:{source:"server_signature_verification",payment_id:paymentId,order_id:orderId}
    });
    if(reconcileError)return json({error:"Payment is captured; order confirmation is being reconciled. Do not pay again."},503);
    return json({verified:true,status:"captured",order_id:tx.order_id,payment_id:paymentId,reused:true});
  }
  if(["partially_refunded","refunded"].includes(tx.status))return json({error:"This payment intent is already settled and cannot be charged again."},409);
  const gatewayResponse=await fetch("https://api.razorpay.com/v1/payments/"+encodeURIComponent(paymentId),{
    headers:{Authorization:"Basic "+btoa(kid+":"+secret)}
  });
  const payment=await gatewayResponse.json();
  if(!gatewayResponse.ok||!payment.id)return json({error:"Could not verify payment with Razorpay"},502);
  if(payment.order_id!==orderId||payment.currency!=="INR"||Number(payment.amount)!==Math.round(Number(tx.amount)*100))
    return json({error:"Payment order, amount, or currency mismatch"},409);
  if(payment.status!=="captured")return json({verified:false,status:payment.status??"pending",message:"Payment is not captured yet"},409);
  if(payment.status==="failed"){
    const {error:failedError}=await admin.rpc("apply_razorpay_payment_event",{
      p_event_id:"verify-failed:"+paymentId,p_event_type:"payment.failed",p_provider_order_id:orderId,
      p_provider_payment_id:paymentId,p_amount_paise:Number(payment.amount),p_currency:String(payment.currency),
      p_payload:{source:"server_payment_status_verification",payment_id:paymentId,order_id:orderId}
    });
    if(failedError)return json({error:"Payment failure status is being reconciled. Do not pay again yet."},503);
    return json({verified:false,status:"failed",can_retry:true,order_id:tx.order_id});
  }
  if(payment.status!=="captured")return json({verified:false,status:payment.status??"pending",message:"Payment is not captured yet. Do not pay again while status is pending."},409);
  const {data:applied,error:applyError}=await admin.rpc("apply_razorpay_payment_event",{
    p_event_id:"verify:"+paymentId,p_event_type:"payment.captured",p_provider_order_id:orderId,
    p_provider_payment_id:paymentId,p_amount_paise:Number(payment.amount),p_currency:String(payment.currency),
    p_payload:{source:"server_signature_verification",payment_id:paymentId,order_id:orderId}
  });
  if(applyError)return json({error:"Payment is captured; order confirmation is being reconciled. Do not pay again."},503);
  return json({verified:true,status:"captured",order_id:tx.order_id,payment_id:paymentId,reused:!!applied?.duplicate});
 }
 if(!path.endsWith("/create-order") && new URL(req.url).searchParams.get("action")!=="create-order")return json({error:"Unknown route"},404);
 const auth=req.headers.get("authorization")??"",token=auth.replace(/^Bearer\\s+/i,"");
 if(!token||token===auth)return json({error:"Authentication required"},401);
 const client=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${token}`}},auth:{persistSession:false}});
 const {data:u,error:ue}=await client.auth.getUser(token);if(ue||!u.user)return json({error:"Invalid session"},401);
 const kid=Deno.env.get("RAZORPAY_KEY_ID"),secret=Deno.env.get("RAZORPAY_KEY_SECRET");
 if(!isTestModeKeyId(kid)||!secret)return json({error:"Test-mode Razorpay credentials are required. Live-mode payment operations are disabled in this build."},503);
 const {data:limitRows,error:limitError}=await admin.rpc("consume_api_rate_limit",{p_subject_id:u.user.id,p_scope:"razorpay-create-order",p_limit:100,p_window_seconds:60});
 if(limitError){console.error("Razorpay rate limit check failed",limitError);return json({error:"Payment protection temporarily unavailable. Please retry shortly."},503);}
 const limitRow=Array.isArray(limitRows)?limitRows[0]:limitRows;
 if(!limitRow?.allowed)return new Response(JSON.stringify({error:"Too many payment requests. Please wait before trying again.",retry_after_seconds:limitRow?.retry_after_seconds??60}),{status:429,headers:{...cors,"Content-Type":"application/json","Retry-After":String(limitRow?.retry_after_seconds??60)}});
 let body:any;try{body=await req.json()}catch{return json({error:"Invalid JSON"},400)}
 const orderId=String(body.order_id??""),idempotencyKey=body.idempotency_key;
 if(!/^[0-9a-f-]{36}$/i.test(orderId))return json({error:"Invalid order_id"},400);
 if(!isUuid(idempotencyKey))return json({error:"A valid payment idempotency UUID is required"},422);

 const {data:claim,error:claimError}=await admin.rpc("claim_razorpay_payment_intent",{
  p_order_id:orderId,p_user_id:u.user.id,p_idempotency_key:idempotencyKey
 });
 if(claimError){console.error("Razorpay payment claim failed",claimError.message);return json({error:"Could not safely reserve this payment. Do not pay again; retry with the same key."},503);}
 if(!claim||Number(claim.status)!==200)return json({error:claim?.error??"Payment could not be started"},Number(claim?.status??500));
 const amount=Number(claim.amount_paise);
 if(!Number.isSafeInteger(amount)||amount<100)return json({error:"The saved order amount is invalid"},409);

 const authHeader="Basic "+btoa(kid+":"+secret);
 const receipt=String(claim.receipt??razorpayReceiptFromKey(idempotencyKey,Number(claim.attempt_number??1)));
 async function fetchByReceipt():Promise<any|null>{
  const response=await fetch("https://api.razorpay.com/v1/orders?receipt="+encodeURIComponent(receipt)+"&count=1",{headers:{Authorization:authHeader}});
  const data=await response.json().catch(()=>({}));
  if(!response.ok)throw new Error(data.error?.description??"Could not recover the Razorpay order by receipt");
  const items=Array.isArray(data.items)?data.items:[];
  return items.find((item:any)=>item.receipt===receipt)??null;
 }
 async function recoverByReceipt():Promise<any|null>{
  for(let attempt=0;attempt<5;attempt++){
   try{
    const recovered=await fetchByReceipt();
    if(recovered)return recovered;
   }catch(_){}
   if(attempt<4)await new Promise(resolve=>setTimeout(resolve,250));
  }
  return null;
 }
 async function fetchById(id:string):Promise<any>{
  const response=await fetch("https://api.razorpay.com/v1/orders/"+encodeURIComponent(id),{headers:{Authorization:authHeader}});
  const data=await response.json().catch(()=>({}));
  if(!response.ok||!data.id)throw new Error(data.error?.description??"Could not verify the saved Razorpay order");
  return data;
 }

 const saved=claim.saved_result&&typeof claim.saved_result==="object"?claim.saved_result:null;
 let gateway:any=null;
 try{
  if(saved?.razorpay_order_id){
   gateway=await fetchById(String(saved.razorpay_order_id));
  }else if(mayCreateRazorpayOrder(claim)){
   // Repeated POSTs use the exact same unique Razorpay receipt for this attempt.
   // Razorpay rejects duplicate receipts and returns the existing order via receipt lookup.
   let createResponse:Response|undefined;
   let createBody:any={};
   try{
    createResponse=await fetch("https://api.razorpay.com/v1/orders",{
     method:"POST",headers:{Authorization:authHeader,"Content-Type":"application/json"},
     body:JSON.stringify({amount,currency:"INR",receipt,notes:{workly_order_id:orderId,workly_payment_key:idempotencyKey}})
    });
    createBody=await createResponse.json().catch(()=>({}));
   }catch(_){
    // The provider may have created the order even when its response was lost.
   }
   if(createResponse?.ok&&createBody.id){
    gateway=createBody;
   }else{
    gateway=await recoverByReceipt();
   }
  }else{
   // All retries are read-only. Never issue a second provider create request.
   try{gateway=await fetchByReceipt();}catch(_){gateway=null;}
  }
  if(!gateway){
   await admin.rpc("mark_razorpay_payment_checking",{p_order_id:orderId,p_user_id:u.user.id,p_idempotency_key:idempotencyKey});
   return json({status:"checking",checking:true,message:"Razorpay has not confirmed the same payment order yet. Do not pay again; Workly Mart is checking it."},202);
  }
 }catch(_){
  await admin.rpc("mark_razorpay_payment_checking",{p_order_id:orderId,p_user_id:u.user.id,p_idempotency_key:idempotencyKey});
  return json({status:"checking",checking:true,message:"Payment order status is being checked with Razorpay. Do not pay again."},202);
 }

 if(!gateway?.id||!matchesRazorpayOrder(gateway,receipt,amount,!!saved?.legacy_reused))
  return json({error:"Razorpay returned an order that does not match this payment key, amount or currency. Manual review required; do not pay again."},409);
 if(Number(gateway.amount)!==amount||gateway.currency!=="INR")
  return json({error:"Razorpay order amount or currency does not match the saved Workly order. Do not pay again."},409);
 if(String(gateway.status??"")==="paid")
  return json({status:"checking",checking:true,message:"Razorpay reports this order as paid. Payment confirmation is being reconciled; do not pay again."},202);

 const paymentResult={razorpay_order_id:String(gateway.id),amount,currency:"INR",receipt:String(gateway.receipt??receipt),provider_status:String(gateway.status??"created"),legacy_reused:!!saved?.legacy_reused};
 const {data:txExisting,error:txLookupError}=await admin.from("payment_transactions")
  .select("id,provider_order_id,status").eq("provider","razorpay").eq("order_id",orderId).in("status",["created","authorized","captured","partially_refunded","refunded"]).order("created_at",{ascending:false}).limit(1).maybeSingle();
 if(txLookupError)return json({error:"Could not verify the saved payment record. Do not pay again."},503);
 if(!txExisting){
  const {error:txInsertError}=await admin.from("payment_transactions").insert({
   order_id:orderId,customer_id:u.user.id,provider:"razorpay",
   provider_order_id:String(gateway.id),amount:amount/100,currency:"INR",status:"created"
  });
  if(txInsertError){
   const {data:winner,error:winnerError}=await admin.from("payment_transactions")
    .select("id,provider_order_id,status").eq("provider","razorpay").eq("order_id",orderId).in("status",["created","authorized","captured","partially_refunded","refunded"]).order("created_at",{ascending:false}).limit(1).maybeSingle();
   if(winnerError||!winner||winner.provider_order_id!==String(gateway.id))
    return json({error:"Payment order exists at Razorpay but its local record needs reconciliation. Do not pay again."},503);
  }
 }else if(txExisting.provider_order_id!==String(gateway.id)){
  return json({error:"A different Razorpay order is already linked to this Workly order. Do not pay again; manual review required."},409);
 }

 const {error:saveError}=await admin.rpc("save_razorpay_payment_intent_result",{
  p_order_id:orderId,p_user_id:u.user.id,p_idempotency_key:idempotencyKey,
  p_provider_order_id:String(gateway.id),p_result:paymentResult
 });
 if(saveError){console.error("Razorpay result persistence failed",saveError.message);return json({status:"checking",checking:true,message:"Razorpay order exists. Workly Mart is saving its confirmation; do not pay again."},202);}
 return json({key_id:kid,razorpay_order_id:String(gateway.id),amount,currency:"INR",order_id:orderId,reused:!!claim.reused||!!saved});
});

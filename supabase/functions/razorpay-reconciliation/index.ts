import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { isTestModeKeyId } from "../_shared/razorpay-idempotency.ts";

const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{
  status,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}
});

Deno.serve(async(req:Request)=>{
  if(req.method!=="POST")return json({error:"Method not allowed"},405);
  const url=Deno.env.get("SUPABASE_URL");
  const service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const kid=Deno.env.get("RAZORPAY_KEY_ID");
  const secret=Deno.env.get("RAZORPAY_KEY_SECRET");
  const authorization=req.headers.get("Authorization")??"";
  if(!url||!service||authorization!=="Bearer "+service)return json({error:"Service authorization required"},401);
  if(!isTestModeKeyId(kid)||!secret)return json({error:"Reconciliation is locked to Razorpay Test Mode. Live keys are refused."},503);

  const admin=createClient(url,service,{auth:{persistSession:false}});
  const startedAt=new Date();
  const from=new Date(startedAt.getTime()-90*24*60*60*1000);
  const fromUnix=Math.floor(from.getTime()/1000);
  const toUnix=Math.floor(startedAt.getTime()/1000);
  const {data:run,error:runError}=await admin.from("razorpay_reconciliation_runs")
    .insert({mode:"test",started_at:startedAt.toISOString(),status:"running"})
    .select("id").single();
  if(runError||!run)return json({error:"Could not start reconciliation run"},500);

  try{
    const localRows:any[]=[];
    for(let offset=0;;offset+=1000){
      const {data,error}=await admin.from("payment_transactions")
        .select("id,order_id,provider_order_id,provider_payment_id,amount,currency,status,created_at")
        .eq("provider","razorpay").gte("created_at",from.toISOString())
        .order("created_at",{ascending:true}).range(offset,offset+999);
      if(error)throw new Error("Could not load local payment transactions: "+error.message);
      localRows.push(...(data??[]));
      if((data??[]).length<1000)break;
    }
    const orderIds=[...new Set(localRows.map(r=>r.order_id).filter(Boolean))];
    const orderMap=new Map<string,any>();
    for(let offset=0;offset<orderIds.length;offset+=500){
      const ids=orderIds.slice(offset,offset+500);
      const {data,error}=await admin.from("orders").select("id,total_amount,subtotal,delivery_fee,payment_status,status").in("id",ids);
      if(error)throw new Error("Could not load local orders: "+error.message);
      for(const order of data??[])orderMap.set(order.id,order);
    }

    const capturedByWorklyOrder=new Map<string,any[]>();
    for(const tx of localRows){
      if(tx.status==="captured"){
        const list=capturedByWorklyOrder.get(tx.order_id)??[];
        list.push(tx);
        capturedByWorklyOrder.set(tx.order_id,list);
      }
    }
    const multipleCapturedOrders:any[]=[];
    for(const [worklyOrderId,capturedRows] of capturedByWorklyOrder){
      if(capturedRows.length>1){
        multipleCapturedOrders.push({
          order_id:worklyOrderId,
          mismatch_type:"multiple_captured_provider_orders_for_one_workly_order",
          local_amount_paise:capturedRows.reduce((sum:number,row:any)=>sum+Math.round(Number(row.amount)*100),0),
          local_payment_status:"multiple_captured",
          details:{captured_attempts:capturedRows.map((row:any)=>({
            provider_order_id:row.provider_order_id,
            provider_payment_id:row.provider_payment_id,
            amount_paise:Math.round(Number(row.amount)*100)
          }))}
        });
      }
    }
    const localByProviderId=new Map<string,any>();
    for(const tx of localRows)if(tx.provider_order_id)localByProviderId.set(tx.provider_order_id,tx);
    const seenProviderIds=new Set<string>();
    const mismatches:any[]=multipleCapturedOrders;
    let providerCount=0;
    const auth="Basic "+btoa(kid+":"+secret);

    for(let skip=0;skip<10000;skip+=100){
      const query=new URLSearchParams({from:String(fromUnix),to:String(toUnix),count:"100",skip:String(skip)});
      query.append("expand[]","payments");
      const response=await fetch("https://api.razorpay.com/v1/orders?"+query.toString(),{headers:{Authorization:auth}});
      const body=await response.json().catch(()=>({}));
      if(!response.ok||!Array.isArray(body.items))throw new Error("Razorpay order-list request failed: "+(body.error?.description??response.status));
      const providerOrders=body.items as any[];
      providerCount+=providerOrders.length;

      for(const providerOrder of providerOrders){
        const providerId=String(providerOrder.id??"");
        if(!providerId)continue;
        const local=localByProviderId.get(providerId);
        const worklyOrderId=String(providerOrder.notes?.workly_order_id??"");\n        const validWorklyOrderId=/^[0-9a-f-]{36}$/i.test(worklyOrderId)?worklyOrderId:null;
        if(!local){
          if(worklyOrderId||String(providerOrder.receipt??"").startsWith("wm_")){
            mismatches.push({
              order_id:validWorklyOrderId,provider_order_id:providerId,
              mismatch_type:"provider_order_without_local_payment",
              provider_amount_paise:Number(providerOrder.amount)||null,
              provider_order_status:providerOrder.status??null,
              details:{receipt:providerOrder.receipt??null,provider_status:providerOrder.status??null}
            });
          }
          continue;
        }
        seenProviderIds.add(providerId);
        const localAmount=Math.round(Number(local.amount)*100);
        const providerAmount=Number(providerOrder.amount);
        const localOrder=orderMap.get(local.order_id);
        const payments=Array.isArray(providerOrder.payments?.items)?providerOrder.payments.items:[];
        const captured=payments.filter((p:any)=>p.status==="captured"&&p.order_id===providerId&&p.currency==="INR");

        if(providerAmount!==localAmount||providerOrder.currency!=="INR"){
          mismatches.push({order_id:local.order_id,provider_order_id:providerId, mismatch_type:"amount_or_currency_mismatch",
            local_amount_paise:localAmount,provider_amount_paise:providerAmount,local_payment_status:local.status,
            provider_order_status:providerOrder.status,details:{local_currency:local.currency,provider_currency:providerOrder.currency}});
        }
        if(captured.length>1){
          mismatches.push({order_id:local.order_id,provider_order_id:providerId,mismatch_type:"multiple_captured_payments",
            local_amount_paise:localAmount,provider_amount_paise:providerAmount,local_payment_status:local.status,
            provider_order_status:providerOrder.status,details:{captured_payment_ids:captured.map((p:any)=>p.id)}});
        }
        if(captured.length===1){
          const payment=captured[0];
          if(Number(payment.amount)!==localAmount){
            mismatches.push({order_id:local.order_id,provider_order_id:providerId,provider_payment_id:payment.id,
              mismatch_type:"captured_payment_amount_mismatch",local_amount_paise:localAmount,provider_amount_paise:Number(payment.amount),
              local_payment_status:local.status,provider_order_status:providerOrder.status,details:{payment_status:payment.status}});
          }
          if(local.status!=="captured"||local.provider_payment_id!==payment.id||String(localOrder?.payment_status??"")!=="paid"){
            mismatches.push({order_id:local.order_id,provider_order_id:providerId,provider_payment_id:payment.id,
              mismatch_type:"provider_captured_local_not_reconciled",local_amount_paise:localAmount,provider_amount_paise:Number(payment.amount),
              local_payment_status:local.status,provider_order_status:providerOrder.status,
              details:{local_order_payment_status:localOrder?.payment_status??null}});
          }
        }else if(local.status==="captured"||String(localOrder?.payment_status??"")==="paid"||providerOrder.status==="paid"){
          mismatches.push({order_id:local.order_id,provider_order_id:providerId,
            mismatch_type:"captured_status_disagreement",local_amount_paise:localAmount,provider_amount_paise:providerAmount,
            local_payment_status:local.status,provider_order_status:providerOrder.status,
            details:{expanded_payment_count:payments.length,local_order_payment_status:localOrder?.payment_status??null}});
        }
      }
      if(providerOrders.length<100)break;
      if(skip>=9900)throw new Error("Razorpay order list exceeded the safe 10,000-order reconciliation window.");
    }

    for(const tx of localRows){
      if(tx.provider_order_id&&!seenProviderIds.has(tx.provider_order_id)){
        mismatches.push({order_id:tx.order_id,provider_order_id:tx.provider_order_id,
          mismatch_type:"local_payment_missing_from_provider_list",local_amount_paise:Math.round(Number(tx.amount)*100),
          local_payment_status:tx.status,details:{local_provider_payment_id:tx.provider_payment_id??null}});
      }
    }

    for(let offset=0;offset<mismatches.length;offset+=200){
      const {error}=await admin.from("razorpay_reconciliation_items")
        .insert(mismatches.slice(offset,offset+200).map(item=>({...item,run_id:run.id})));
      if(error)throw new Error("Could not save reconciliation mismatches: "+error.message);
    }
    const {error:finishError}=await admin.from("razorpay_reconciliation_runs").update({
      completed_at:new Date().toISOString(),checked_count:localRows.length,
      mismatch_count:mismatches.length,status:"completed"
    }).eq("id",run.id);
    if(finishError)throw new Error("Could not complete reconciliation run: "+finishError.message);
    return json({run_id:run.id,mode:"test",local_transactions_checked:localRows.length,
      provider_orders_seen:providerCount,mismatch_count:mismatches.length,
      message:mismatches.length?"Mismatches recorded for admin review. No refunds or payment changes were made.":"No mismatches found. No refunds or payment changes were made."});
  }catch(error){
    const message=error instanceof Error?error.message:"Unknown reconciliation error";
    await admin.from("razorpay_reconciliation_runs").update({
      completed_at:new Date().toISOString(),status:"failed",error_message:message
    }).eq("id",run.id);
    return json({error:message,run_id:run.id},500);
  }
});

import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
const cors={"Access-Control-Allow-Origin":"*","Access-Control-Allow-Headers":"authorization, x-client-info, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS"};
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...cors,"Content-Type":"application/json"}});
Deno.serve(async(req:Request)=>{
 if(req.method==="OPTIONS")return new Response("ok",{headers:cors});
 if(req.method!=="POST")return json({error:"Method not allowed"},405);
 try{
  const url=Deno.env.get("SUPABASE_URL")!,anon=Deno.env.get("SUPABASE_ANON_KEY")!,service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const authorization=req.headers.get("Authorization");if(!authorization)return json({error:"Sign in required"},401);
  const caller=createClient(url,anon,{global:{headers:{Authorization:authorization}},auth:{persistSession:false,autoRefreshToken:false}});
  const {data:auth,error:authError}=await caller.auth.getUser();if(authError||!auth.user)return json({error:"Invalid session"},401);
  const db=createClient(url,service,{auth:{persistSession:false,autoRefreshToken:false}});
  const {data:profile}=await db.from("profiles").select("role").eq("id",auth.user.id).maybeSingle();
  if(profile?.role!=="admin"||(auth.user.email||"").toLowerCase()!=="gohilvishal7600@gmail.com")return json({error:"Authorised Workly Farm admin access required"},403);
  const body=await req.json(),shipmentId=String(body.shipment_id||""),invoiceRef=String(body.invoice_ref||"").trim(),amount=Number(body.delivery_charge);
  if(!shipmentId||!invoiceRef||body.delivery_charge===undefined||body.delivery_charge===""||!Number.isFinite(amount)||amount<0||amount>=1000000000)return json({error:"Shipment, invoice reference and valid actual charge are required."},400);
  const breakdown={freight:body.freight==null||body.freight===""?null:Number(body.freight),tax:body.tax==null||body.tax===""?null:Number(body.tax),cod:body.cod==null||body.cod===""?null:Number(body.cod),other:body.other==null||body.other===""?null:Number(body.other),note:String(body.note||"").trim().slice(0,500)};
  for(const v of [breakdown.freight,breakdown.tax,breakdown.cod,breakdown.other])if(v!==null&&(!Number.isFinite(v)||v<0||v>=1000000000))return json({error:"Charge breakdown values must be non-negative numbers."},400);
  const {data,error}=await db.rpc("reconcile_seller_wallet_shipment_charge",{p_shipment_id:shipmentId,p_delivery_charge:amount,p_invoice_ref:invoiceRef,p_breakdown:breakdown,p_confirmed_by:auth.user.id});
  if(error)throw error;return json({success:true,result:data});
 }catch(error){console.error("shiprocket-charge-reconcile",error);return json({error:error instanceof Error?error.message:"Charge reconciliation failed."},500);}
});
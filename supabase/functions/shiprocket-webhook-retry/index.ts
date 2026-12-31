import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json"}});
Deno.serve(async(req:Request)=>{
 if(req.method!=="POST")return json({error:"Method not allowed"},405);
 try{
  const url=Deno.env.get("SUPABASE_URL")!,anon=Deno.env.get("SUPABASE_ANON_KEY")!,service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const authorization=req.headers.get("Authorization");if(!authorization)return json({error:"Sign in required"},401);
  const caller=createClient(url,anon,{global:{headers:{Authorization:authorization}},auth:{persistSession:false}});
  const {data:auth,error:authError}=await caller.auth.getUser();if(authError||!auth.user)return json({error:"Invalid session"},401);
  const db=createClient(url,service,{auth:{persistSession:false,autoRefreshToken:false}});
  const {data:profile,error:profileError}=await db.from("profiles").select("role").eq("id",auth.user.id).maybeSingle();
  if(profileError)throw profileError;if(profile?.role!=="admin")return json({error:"Admin access required"},403);
  const {data:limitRows,error:limitError}=await db.rpc("consume_api_rate_limit",{p_subject_id:auth.user.id,p_scope:"shiprocket-webhook-retry",p_limit:5,p_window_seconds:60});
  if(limitError){console.error("rate limit check failed",limitError);return json({error:"Request protection temporarily unavailable. Please retry shortly."},503);}
  const limitRow=Array.isArray(limitRows)?limitRows[0]:limitRows;
  if(!limitRow?.allowed)return new Response(JSON.stringify({error:"Too many requests. Please wait before trying again.",retry_after_seconds:limitRow?.retry_after_seconds??60}),{status:429,headers:{...cors,"Content-Type":"application/json","Retry-After":String(limitRow?.retry_after_seconds??60)}});
  const body=await req.json(),eventId=String(body.event_id||"").trim();if(!eventId)return json({error:"event_id is required"},422);
  const {data:event,error:eventError}=await db.from("shiprocket_webhook_events").select("id,event_status,payload,retry_count").eq("id",eventId).maybeSingle();
  if(eventError)throw eventError;if(!event)return json({error:"Webhook event not found"},404);
  if(event.event_status!=="failed")return json({error:"Only failed webhook events can be retried."},409);
  const token=Deno.env.get("SHIPROCKET_WEBHOOK_TOKEN");if(!token)return json({error:"Shiprocket webhook token is not configured."},503);
  const endpoint=url+"/functions/v1/shiprocket-webhook";
  const response=await fetch(endpoint,{method:"POST",headers:{"Content-Type":"application/json","x-api-key":token,"x-workly-retry":"true"},body:JSON.stringify(event.payload||{})});
  const result=await response.json().catch(()=>({}));
  await db.from("shiprocket_webhook_events").update({retry_count:Number(event.retry_count||0)+1}).eq("id",eventId);
  if(!response.ok)return json({success:false,error:result.error||"Webhook retry failed",retry_count:Number(event.retry_count||0)+1},502);
  return json({success:true,result,retry_count:Number(event.retry_count||0)+1});
 }catch(e){console.error("shiprocket-webhook-retry",e);return json({error:e instanceof Error?e.message:"Retry failed"},500);}
});

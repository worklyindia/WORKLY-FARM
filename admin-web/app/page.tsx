"use client";
import {useEffect,useState} from "react";
import {createClient,SupabaseClient} from "@supabase/supabase-js";
type Row=Record<string,any>;
const url=process.env.NEXT_PUBLIC_SUPABASE_URL||"";
const key=process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY||"";
const tables=["seller_profiles","products","orders","return_requests","delivery_assignments","payment_transactions"];
export default function Home(){
 const [db,setDb]=useState<SupabaseClient|null>(null),[user,setUser]=useState<any>(null);
 const [email,setEmail]=useState(""),[password,setPassword]=useState(""),[tab,setTab]=useState("overview");
 const [data,setData]=useState<Record<string,Row[]>>({}),[topSellers,setTopSellers]=useState<Row[]>([]),[message,setMessage]=useState(""),[busy,setBusy]=useState(false);
 useEffect(()=>{if(!url||!key)return;const c=createClient(url,key);setDb(c);c.auth.getSession().then(({data})=>{if(data.session)setUser(data.session.user)});},[]);
 async function load(){
  if(!db||!user)return;setBusy(true);
  const {data:profile}=await db.from("profiles").select("role").eq("id",user.id).single();
  if(profile?.role!=="admin"){setMessage("Admin access required.");await db.auth.signOut();setUser(null);setBusy(false);return}
  const result=await Promise.all(tables.map(t=>db.from(t).select("*").order(t==="delivery_assignments"?"assigned_at":"created_at",{ascending:false}).limit(100)));
  const next:Record<string,Row[]>={};tables.forEach((t,i)=>{next[t]=result[i].data??[]});setData(next);
  const ranked=await Promise.all((next.seller_profiles??[]).filter(s=>s.verification_status==="approved").map(async s=>{const {data:count}=await db.rpc("get_seller_follower_count",{p_seller_id:s.id});return {...s,follower_count:Number(count??0)}}));
  setTopSellers(ranked.sort((a,b)=>b.follower_count-a.follower_count).slice(0,10));setBusy(false);
 }
 useEffect(()=>{void load()},[db,user]);
 async function signIn(){if(!db)return;setBusy(true);const {data,error}=await db.auth.signInWithPassword({email,password});if(error)setMessage(error.message);else setUser(data.user);setBusy(false)}
 async function logout(){await db?.auth.signOut();setUser(null);setData({})}
 async function update(table:string,id:string,patch:Row){if(!db)return;setBusy(true);const {error}=await db.from(table).update(patch).eq("id",id);setMessage(error?.message??"Updated");await load()}
 async function reviewReturn(id:string,status:string){if(!db)return;setBusy(true);const {error}=await db.rpc("admin_review_return_request",{p_request_id:id,p_status:status,p_admin_note:"Reviewed in Workly Farm Admin"});setMessage(error?.message??"Return updated");await load()}
 async function issueRefund(row:Row){
  if(!db)return;const value=window.prompt("Refund amount in INR (not above remaining captured payment):");if(value===null)return;
  const amount=Number(value);if(!Number.isFinite(amount)||amount<=0){setMessage("Enter a valid amount.");return}
  const {data:{session}}=await db.auth.getSession();if(!session)return;setBusy(true);
  const res=await fetch(url+"/functions/v1/razorpay-payments/create-refund",{method:"POST",headers:{Authorization:"Bearer "+session.access_token,apikey:key,"Content-Type":"application/json"},body:JSON.stringify({return_request_id:row.id,amount})});
  const body=await res.json();setMessage(res.ok?"Refund submitted; final status is confirmed by Razorpay webhook.":body.error??"Refund failed");await load();
 }
 if(!url||!key)return <main className="wrap"><h1>WORKLY FARM Admin</h1><p>Configure Supabase URL and publishable key in Vercel environment variables.</p></main>;
 if(!user)return <main className="login"><section className="panel"><h1>WORKLY FARM</h1><p>Admin Dashboard</p><input placeholder="Admin email" value={email} onChange={e=>setEmail(e.target.value)}/><input placeholder="Password" type="password" value={password} onChange={e=>setPassword(e.target.value)}/><button disabled={busy} onClick={signIn}>Sign in</button><small>{message}</small></section></main>;
 return <main className="wrap"><header><div><h1>WORKLY FARM</h1><p>Marketplace administration</p></div><button className="light" onClick={logout}>Sign out</button></header>
 <nav>{["overview","top-sellers",...tables].map(t=><button key={t} className={tab===t?"active":""} onClick={()=>setTab(t)}>{t.replaceAll("_"," ")}</button>)}</nav>
 {message&&<p className="notice">{message}</p>}{busy&&<p>Loading…</p>}
 {tab==="overview"?<section className="cards">{tables.map(t=><article className="panel" key={t}><span>{t.replaceAll("_"," ")}</span><strong>{data[t]?.length??0}</strong></article>)}</section>:tab==="seller_performance"?<section className="panel"><h2>Seller performance</h2><p>Approved sellers ranked by delivered sales.</p><div className="table">{performance.map(row=><article className="record" key={row.seller_id}><div><b>{row.store_name}</b><p>{row.follower_count} followers • {row.active_products} active products</p><small>{row.delivered_orders} delivered orders</small></div><strong>₹{Number(row.gross_sales??0).toLocaleString("en-IN")}</strong></article>)}{performance.length===0&&<p>No approved seller performance data yet.</p>}</div></section>:
 <section className="panel"><h2>{tab.replaceAll("_"," ")}</h2><div className="table">{(data[tab]??[]).map(row=><article className="record" key={row.id}><div><b>{row.store_name||row.name||row.full_name||row.order_id||row.provider_order_id||row.id}</b><p>{row.verification_status||row.status||row.payment_status||row.created_at}</p><small>{row.phone||row.reason||row.provider||row.customer_id||""}{tab==="products"&&Number(row.discount_percent)>0?" • "+row.discount_percent+"% discount":""}</small></div><div className="actions">
 {tab==="seller_profiles"&&row.verification_status==="pending"&&<><button onClick={()=>update(tab,row.id,{verification_status:"approved"})}>Approve</button><button className="danger" onClick={()=>update(tab,row.id,{verification_status:"rejected"})}>Reject</button></>}
 {tab==="products"&&row.status==="pending_review"&&<><button onClick={()=>update(tab,row.id,{status:"active"})}>Publish</button><button className="danger" onClick={()=>update(tab,row.id,{status:"rejected"})}>Reject</button></>}
 {tab==="return_requests"&&row.status==="requested"&&<><button onClick={()=>reviewReturn(row.id,"approved")}>Approve return</button><button className="danger" onClick={()=>reviewReturn(row.id,"rejected")}>Reject</button></>}
 {tab==="return_requests"&&["approved","received"].includes(row.status)&&<button onClick={()=>issueRefund(row)}>Issue refund</button>}
 </div></article>)}</div></section>}
 <footer>Supabase RLS enforced • Admin-only access</footer></main>
}

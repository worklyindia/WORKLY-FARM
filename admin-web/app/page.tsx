"use client";
import { useEffect, useState } from "react";
import { createClient, SupabaseClient } from "@supabase/supabase-js";
const url=process.env.NEXT_PUBLIC_SUPABASE_URL||"", key=process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY||"";
type Row=Record<string,any>;
export default function Home(){
 const [db,setDb]=useState<SupabaseClient|null>(null),[email,setEmail]=useState(""),[password,setPassword]=useState(""),[user,setUser]=useState<any>(null),[tab,setTab]=useState("overview"),[data,setData]=useState<Record<string,Row[]>>({}),[message,setMessage]=useState(""),[busy,setBusy]=useState(false);
 useEffect(()=>{if(url&&key){const c=createClient(url,key);setDb(c);c.auth.getSession().then(({data})=>{if(data.session)setUser(data.session.user)})}},[]);
 async function signIn(){if(!db)return;setBusy(true);const {data,error}=await db.auth.signInWithPassword({email,password});if(error)setMessage(error.message);else setUser(data.user);setBusy(false)}
 async function load(){if(!db||!user)return;setBusy(true);const {data:p}=await db.from("profiles").select("role").eq("id",user.id).single();if(p?.role!=="admin"){setMessage("Admin access required.");await db.auth.signOut();setUser(null);setBusy(false);return}
 const names=["seller_profiles","products","orders","return_requests","delivery_assignments","payment_transactions"];
 const result=await Promise.all(names.map(n=>db.from(n).select("*").order("created_at",{ascending:false}).limit(100)));
 const next:Record<string,Row[]>={};names.forEach((n,i)=>{next[n]=result[i].data??[]});setData(next);setBusy(false)}
 useEffect(()=>{load()},[db,user]);
 async function update(table:string,id:string,patch:Row){if(!db)return;setBusy(true);const {error}=await db.from(table).update(patch).eq("id",id);setMessage(error?.message??"Updated");await load()}
 async function reviewReturn(id:string,status:string){if(!db)return;setBusy(true);const {error}=await db.rpc("admin_review_return_request",{p_request_id:id,p_status:status,p_admin_note:"Reviewed in Workly Farm Admin"});setMessage(error?.message??"Return request updated");await load()}
 async function logout(){await db?.auth.signOut();setUser(null);setData({})}
 if(!url||!key)return <main className="wrap"><h1>WORKLY FARM Admin</h1><p>Set NEXT_PUBLIC_SUPABASE_URL and NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY in Vercel project settings.</p></main>;
 if(!user)return <main className="login"><section className="panel"><h1>WORKLY FARM</h1><p>Admin Dashboard</p><input placeholder="Admin email" value={email} onChange={e=>setEmail(e.target.value)}/><input placeholder="Password" type="password" value={password} onChange={e=>setPassword(e.target.value)}/><button onClick={signIn} disabled={busy}>Sign in</button><small>{message}</small></section></main>;
 const tabs=["overview","seller_profiles","products","orders","return_requests","delivery_assignments","payment_transactions"];
 return <main className="wrap"><header><div><h1>WORKLY FARM</h1><p>Marketplace administration</p></div><button className="light" onClick={logout}>Sign out</button></header>
 <nav>{tabs.map(t=><button className={tab===t?"active":""} key={t} onClick={()=>setTab(t)}>{t.replaceAll("_"," ")}</button>)}</nav>
 {message&&<p className="notice">{message}</p>}
 {busy&&<p>Loading…</p>}
 {tab==="overview"?<section className="cards">{tabs.slice(1).map(t=><article className="panel" key={t}><span>{t.replaceAll("_"," ")}</span><strong>{data[t]?.length??0}</strong></article>)}</section>:<section className="panel"><h2>{tab.replaceAll("_"," ")}</h2><div className="table">{(data[tab]??[]).map(row=><article className="record" key={row.id}><div><b>{row.store_name||row.name||row.full_name||row.order_id||row.provider_order_id||row.id}</b><p>{row.verification_status||row.status||row.payment_status||row.created_at}</p><small>{row.phone||row.reason||row.provider||row.customer_id||""}</small></div><div className="actions">
 {tab==="seller_profiles"&&row.verification_status==="pending"&&<><button onClick={()=>update(tab,row.id,{verification_status:"approved"})}>Approve</button><button className="danger" onClick={()=>update(tab,row.id,{verification_status:"rejected"})}>Reject</button></>}
 {tab==="products"&&row.status==="pending_review"&&<><button onClick={()=>update(tab,row.id,{status:"active"})}>Publish</button><button className="danger" onClick={()=>update(tab,row.id,{status:"rejected"})}>Reject</button></>}
 {tab==="return_requests"&&row.status==="requested"&&<><button onClick={()=>reviewReturn(row.id,"approved")}>Approve return</button><button className="danger" onClick={()=>reviewReturn(row.id,"rejected")}>Reject</button></>}
 </div></article>)}</div></section>}
 <footer>Supabase RLS enforced • Admin-only dashboard</footer></main>
}

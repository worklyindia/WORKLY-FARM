"use client";
import {useCallback,useEffect,useState} from "react";
import type {SupabaseClient} from "@supabase/supabase-js";

type Run={id:string;mode:string;started_at:string;completed_at:string|null;checked_count:number;mismatch_count:number;status:string;error_message:string|null};
type Item={id:string;order_id:string|null;provider_order_id:string|null;provider_payment_id:string|null;mismatch_type:string;local_amount_paise:number|null;provider_amount_paise:number|null;local_payment_status:string|null;provider_order_status:string|null;details:any;created_at:string};
const dateText=(v:string|null)=>v?new Date(v).toLocaleString("en-IN"):"—";
const money=(v:number|null)=>v==null?"—":new Intl.NumberFormat("en-IN",{style:"currency",currency:"INR"}).format(v/100);
const short=(v:string|null)=>v?v.slice(0,8):"—";

export default function RazorpayReconciliation({db,onBack}:{db:SupabaseClient;onBack:()=>void}){
 const [runs,setRuns]=useState<Run[]>([]);
 const [selected,setSelected]=useState<string>("");
 const [items,setItems]=useState<Item[]>([]);
 const [loading,setLoading]=useState(true);
 const [message,setMessage]=useState("");
 const load=useCallback(async()=>{
  setLoading(true);setMessage("");
  try{
   const {data,error}=await db.from("razorpay_reconciliation_runs").select("*").order("started_at",{ascending:false}).limit(30);
   if(error)throw error;
   const next=(data??[]) as Run[];setRuns(next);
   const runId=selected&&next.some(r=>r.id===selected)?selected:(next[0]?.id??"");
   setSelected(runId);
   if(runId){
    const {data:rows,error:itemError}=await db.from("razorpay_reconciliation_items").select("*").eq("run_id",runId).order("created_at",{ascending:false}).limit(500);
    if(itemError)throw itemError;
    setItems((rows??[]) as Item[]);
   }else setItems([]);
  }catch(e:any){setMessage(e?.message||"Could Not Load Razorpay Reconciliation Reports.");}
  finally{setLoading(false);}
 },[db,selected]);
 useEffect(()=>{void load();},[load]);
 async function selectRun(id:string){
  setSelected(id);setLoading(true);setMessage("");
  const {data,error}=await db.from("razorpay_reconciliation_items").select("*").eq("run_id",id).order("created_at",{ascending:false}).limit(500);
  if(error)setMessage(error.message);else setItems((data??[]) as Item[]);
  setLoading(false);
 }
 const active=runs.find(r=>r.id===selected);
 return <div className="am-root">
  <header className="am-header">
   <button className="am-icon-btn" onClick={onBack} aria-label="Back">‹</button>
   <div className="am-heading"><h1>Razorpay Reconciliation</h1><p>Test Mode · Read Only · No Automatic Refunds</p></div>
   <button className="am-icon-btn" onClick={()=>void load()} disabled={loading} aria-label="Refresh reports"><span className={loading?"am-spin":""}>↻</span></button>
  </header>
  {message&&<p className="notice">{message}</p>}
  <section className="cards">
   <article className="panel"><span>Latest Run</span><strong>{active?dateText(active.started_at):"—"}</strong></article>
   <article className="panel"><span>Transactions Checked</span><strong>{active?.checked_count??0}</strong></article>
   <article className="panel"><span>Mismatches</span><strong>{active?.mismatch_count??0}</strong></article>
  </section>
  <section className="panel">
   <div className="section-head"><div><h2>Nightly Reports</h2><p>Compares recent local payment records with Razorpay Test Mode orders and payments.</p></div></div>
   <div className="table">{runs.map(run=><article className="record" key={run.id}>
    <div><b>{dateText(run.started_at)}</b><p>{run.status} · {run.checked_count} checked · {run.mismatch_count} mismatches · {run.mode.toUpperCase()}</p>{run.error_message&&<small>{run.error_message}</small>}</div>
    <button className={selected===run.id?"":"light"} onClick={()=>void selectRun(run.id)}>View Report</button>
   </article>)}{runs.length===0&&!loading&&<p>No reconciliation runs yet. Configure the scheduled workflow and run it once manually.</p>}</div>
  </section>
  <section className="panel">
   <h2>Mismatch Details</h2>
   <p>These are investigation alerts only. Workly Mart does not issue refunds or alter payment status from this report.</p>
   <div className="table">{items.map(item=><article className="record" key={item.id}>
    <div style={{width:"100%"}}>
     <b>{item.mismatch_type.replaceAll("_"," ").toUpperCase()}</b>
     <p>Workly Order: {short(item.order_id)} · Razorpay Order: {item.provider_order_id||"Missing"}</p>
     <small>Provider Payment: {item.provider_payment_id||"—"}</small>
     <p>Local: {money(item.local_amount_paise)} · Razorpay: {money(item.provider_amount_paise)}</p>
     <small>Local Status: {item.local_payment_status||"—"} · Provider Status: {item.provider_order_status||"—"}</small>
     {item.details&&<details><summary>Evidence</summary><pre style={{whiteSpace:"pre-wrap",overflowWrap:"anywhere"}}>{JSON.stringify(item.details,null,2)}</pre></details>}
    </div>
   </article>)}{items.length===0&&!loading&&<p>No mismatches recorded for this run.</p>}</div>
  </section>
 </div>;
}

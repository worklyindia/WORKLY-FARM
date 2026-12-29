"use client";
import {useCallback,useEffect,useMemo,useState} from "react";
import type {SupabaseClient} from "@supabase/supabase-js";
import SellerAccountModeration from "./seller-account-moderation";
import BusinessIdentitySettings from "./business-identity-settings";
type Row=Record<string,any>;
type RecordRow=Row&{id:string;kind:"event"|"ndr"};
const CUSTOMER=[["customer_cod_refusal","Customer Refused COD Delivery"],["customer_unavailable","Customer Unavailable For COD Delivery"]] as const;
const SELLER=[["seller_wrong_item","Seller Sent Wrong Item"],["seller_quality_failure","Verified Seller Product Quality Failure"],["seller_no_dispatch","Seller Failed To Dispatch"]] as const;
const DATES=[["all","All Time"],["today","Today"],["7","7 Day"],["30","30 Day"],["6m","6 Month"],["1y","1 Year"]] as const;
const short=(v:any)=>String(v||"").slice(0,8);
const pretty=(v:any)=>String(v||"Unknown").replaceAll("_"," ").replaceAll("."," ").replace(/\b\w/g,c=>c.toUpperCase());
const date=(v:any)=>v?new Date(v).toLocaleString("en-IN",{day:"2-digit",month:"short",year:"numeric",hour:"2-digit",minute:"2-digit"}):"—";
const start=(p:string)=>{if(p==="all")return null;const d=new Date();d.setHours(0,0,0,0);if(p==="7"||p==="30")d.setDate(d.getDate()-Number(p)+1);if(p==="6m")d.setMonth(d.getMonth()-6);if(p==="1y")d.setFullYear(d.getFullYear()-1);return d.getTime();};
const cell=(v:any)=>'"'+String(v??"").replaceAll('"','""')+'"';

export default function AdminModeration({db,onBack}:{db:SupabaseClient;onBack:()=>void}){
 const [orders,setOrders]=useState<Row[]>([]),[history,setHistory]=useState<Row[]>([]);
 const [view,setView]=useState<"events"|"sellers"|"business">("events");
 const [loading,setLoading]=useState(true),[saving,setSaving]=useState(false),[message,setMessage]=useState("");
 const [scope,setScope]=useState("all"),[period,setPeriod]=useState("all"),[eventFilter,setEventFilter]=useState("all"),[search,setSearch]=useState("");
 const [selected,setSelected]=useState<RecordRow|null>(null),[detailTab,setDetailTab]=useState<"details"|"raw">("details"),[recordOpen,setRecordOpen]=useState(false);
 const [subjectType,setSubjectType]=useState<"customer"|"seller">("customer"),[orderId,setOrderId]=useState(""),[sellerId,setSellerId]=useState("");
 const [eventCode,setEventCode]=useState<string>(CUSTOMER[0][0]),[reason,setReason]=useState(""),[evidence,setEvidence]=useState("");
 const load=useCallback(async()=>{
  setLoading(true);setMessage("");
  try{
   const [o,h]=await Promise.all([
    db.from("orders").select("id,customer_id,payment_method,status,created_at,order_items(seller_id,seller_profiles(store_name)),shiprocket_shipments(id,awb_code,current_status,ndr_reason,ndr_payload,ndr_review_status,ndr_last_synced_at,ndr_classification,ndr_buyer_response,ndr_proof_reference,ndr_evidence_source)").order("created_at",{ascending:false}).limit(300),
    db.from("marketplace_trust_events").select("*").order("created_at",{ascending:false}).limit(500)
   ]);
   if(o.error)throw o.error;if(h.error)throw h.error;
   setOrders(o.data??[]);setHistory(h.data??[]);
   setOrderId(v=>(o.data??[]).some((x:any)=>x.id===v)?v:(o.data?.[0]?.id??""));
  }catch(e:any){setMessage(e?.message||"Could Not Load Moderation Data. Check Admin Access And Database Migrations.");}
  finally{setLoading(false);}
 },[db]);
 useEffect(()=>{void load();},[load]);
 const ndr=useMemo<RecordRow[]>(()=>orders.flatMap(o=>{
  const ss=Array.isArray(o.shiprocket_shipments)?o.shiprocket_shipments:o.shiprocket_shipments?[o.shiprocket_shipments]:[];
  return ss.filter((s:Row)=>!!(s.ndr_reason||s.ndr_classification||(s.ndr_payload&&typeof s.ndr_payload==="object"&&Object.keys(s.ndr_payload).length>0))).map((s:Row)=>({...s,id:"ndr:"+s.id,kind:"ndr" as const,created_at:s.ndr_last_synced_at||o.created_at,order_id:o.id,customer_id:o.customer_id,order_status:o.status,subject_type:"carrier",subject_id:o.customer_id,event_code:"carrier_ndr",reason:s.ndr_reason||s.ndr_classification||"Carrier NDR",evidence_ref:s.ndr_proof_reference||s.awb_code||"Carrier Record"}));
 }),[orders]);
 const records=useMemo<RecordRow[]>(()=>[...history.map(x=>({...x,id:String(x.id),kind:"event" as const} as RecordRow)),...ndr].sort((a,b)=>new Date(b.created_at).getTime()-new Date(a.created_at).getTime()),[history,ndr]);
 const visible=useMemo(()=>{const q=search.trim().toLowerCase(),since=start(period);return records.filter(r=>{
  if(scope==="customer"&&r.subject_type!=="customer")return false;
  if(scope==="seller"&&r.subject_type!=="seller")return false;
  if(scope==="ndr"&&r.kind!=="ndr")return false;
  if(eventFilter!=="all"&&r.event_code!==eventFilter)return false;
  if(since!==null&&new Date(r.created_at).getTime()<since)return false;
  return [r.subject_id,r.subject_type,r.event_code,r.order_id,r.reason,r.evidence_ref,r.awb_code,r.current_status].join(" ").toLowerCase().includes(q);
 });},[records,scope,period,eventFilter,search]);
 if(view==="sellers")return <SellerAccountModeration db={db} onBack={()=>setView("events")}/>;
 if(view==="business")return <BusinessIdentitySettings db={db} onBack={()=>setView("events")}/>;
 const order=orders.find(o=>o.id===orderId)||null;
 const sellers=useMemo(()=>{const m=new Map<string,string>();for(const i of order?.order_items??[])if(i.seller_id)m.set(i.seller_id,i.seller_profiles?.store_name||"Seller");return Array.from(m,([id,name])=>({id,name}));},[order]);
 const available=orders.filter(o=>subjectType==="customer"?o.payment_method==="cod":(o.order_items??[]).length>0);
 const customerCount=history.filter(x=>x.subject_type==="customer").length,sellerCount=history.filter(x=>x.subject_type==="seller").length;
 function changeType(v:"customer"|"seller"){setSubjectType(v);setEventCode(v==="customer"?CUSTOMER[0][0]:SELLER[0][0]);setSellerId("");const first=orders.find(o=>v==="customer"?o.payment_method==="cod":(o.order_items??[]).length>0);setOrderId(first?.id??"");}
 async function save(){
  if(!order||reason.trim().length<8||evidence.trim().length<3){setMessage("Select An Eligible Order And Enter A Detailed Reason And Evidence Reference.");return;}
  const sid=subjectType==="customer"?order.customer_id:(sellerId||sellers[0]?.id);if(!sid){setMessage("Select The Seller Linked To This Order.");return;}
  if(!window.confirm("Save This Verified Moderation Event? This Can Affect Automatic Account Protection Rules."))return;
  setSaving(true);setMessage("");
  try{const {error}=await db.rpc("admin_record_marketplace_trust_event",{p_subject_type:subjectType,p_subject_id:sid,p_order_id:order.id,p_event_code:eventCode,p_reason:reason.trim(),p_evidence_ref:evidence.trim()});if(error)throw error;setRecordOpen(false);setReason("");setEvidence("");await load();setMessage("Verified Event Saved. Trust Protection Rules Will Apply Automatically.");}
  catch(e:any){setMessage(e?.message||"Could Not Save Event. Check Evidence And Duplicate Event Rules.");}finally{setSaving(false);}
 }
 function exportCsv(){const rows=[["Record Type","Account Type","Account ID","Order ID","Event","Reason","Evidence","Status","Date"],...visible.map(r=>[r.kind,r.subject_type,r.subject_id,r.order_id,r.event_code,r.reason,r.evidence_ref,r.ndr_review_status||r.order_status,r.created_at])];const csv=rows.map(row=>row.map(cell).join(",")).join("\r\n");const u=URL.createObjectURL(new Blob([csv],{type:"text/csv;charset=utf-8"}));const a=document.createElement("a");a.href=u;a.download="workly-farm-moderation-history.csv";a.click();URL.revokeObjectURL(u);}
 return <div className="am-root">
  <header className="am-header"><button className="am-icon-btn" aria-label="Back to Admin Dashboard" onClick={()=>{setSelected(null);setRecordOpen(false);onBack();}}>‹</button><div className="am-heading"><h1>Admin Moderation</h1><p>Marketplace Trust & Safety</p></div><button className="am-icon-btn" onClick={()=>void load()} disabled={loading} aria-label="Refresh"><span className={loading?"am-spin":""}>↻</span></button><button className="am-icon-btn" onClick={exportCsv} aria-label="Export CSV">⇩</button></header>\n  <nav className="am-groups"><button className={view==="events"?"active":""} onClick={()=>setView("events")}>Trust Events</button><button className={view==="sellers"?"active":""} onClick={()=>setView("sellers")}>Seller Accounts</button><button className={view==="business"?"active":""} onClick={()=>setView("business")}>Business Identity & Legal</button></nav>
  <nav className="am-groups">{[["all","All",records.length],["customer","Customers",customerCount],["seller","Sellers",sellerCount],["ndr","Carrier NDR",ndr.length]].map(([k,l,n])=><button key={String(k)} className={scope===k?"active":""} onClick={()=>{setScope(String(k));setEventFilter("all");}}>{l}<span>{n}</span></button>)}</nav>
  <main className="am-main"><section className="am-scroll">
   <div className="am-stats">{[["Total Records",records.length],["Verified Events",history.length],["Customer Events",customerCount],["Carrier NDR Cases",ndr.length]].map(([l,n])=><div key={String(l)}><strong>{loading?"—":Number(n).toLocaleString("en-IN")}</strong><span>{l}</span></div>)}</div>
   <div className="am-tools"><input placeholder="Search account, order, AWB, event or evidence…" value={search} onChange={e=>setSearch(e.target.value)}/><select value={eventFilter} onChange={e=>setEventFilter(e.target.value)}><option value="all">All Event Names</option>{[...CUSTOMER,...SELLER].map(([v,l])=><option key={v} value={v}>{l}</option>)}<option value="carrier_ndr">Carrier NDR</option></select></div>
   <nav className="am-dates">{DATES.map(([v,l])=><button key={v} className={period===v?"active":""} onClick={()=>setPeriod(v)}>{l}</button>)}</nav>
   {message&&<div className="am-notice">{message}</div>}
   <div className="am-list">{loading?<div className="am-empty">Loading Moderation Records…</div>:visible.length===0?<div className="am-empty"><strong>No Moderation Records</strong><span>Verified events and carrier NDR evidence will appear here.</span></div>:visible.map(r=><button type="button" className="am-record" key={r.id} onClick={()=>{setSelected(r);setDetailTab("details");}}>
    <div className="am-record-top"><span className={"am-pill "+(r.kind==="ndr"?"am-pill-warn":r.subject_type==="seller"?"am-pill-info":"am-pill-good")}>{r.kind==="ndr"?"Carrier NDR":pretty(r.event_code)}</span><b>{r.kind==="ndr"?"Review Required":"Verified"}</b></div>
    <div className="am-record-id">{r.kind==="ndr"?"AWB "+(r.awb_code||"Not Available"):pretty(r.subject_type)+" · "+short(r.subject_id)}</div><p>{r.reason||pretty(r.event_code)} · Order #{short(r.order_id)}</p>
    <div className="am-meta"><time>{date(r.created_at)}</time><span>{r.kind==="ndr"?pretty(r.current_status):pretty(r.order_status)}</span><span>{r.evidence_ref||"Evidence Not Linked"}</span></div>
   </button>)}</div>
  </section></main>
  <button className="am-fab" onClick={()=>{setRecordOpen(true);setMessage("");}}>＋ <span>Record Verified Event</span></button>
  {selected&&<section className="am-detail"><header className="am-detail-head"><button className="am-icon-btn" onClick={()=>setSelected(null)} aria-label="Back">‹</button><div className="am-heading"><h1>Event Details</h1><p>{selected.kind==="ndr"?"Carrier NDR Evidence":pretty(selected.event_code)}</p></div><button className="am-icon-btn" onClick={()=>navigator.clipboard?.writeText(JSON.stringify(selected,null,2))} aria-label="Copy details">⧉</button></header>
   <div className="am-detail-tabs"><button className={detailTab==="details"?"active":""} onClick={()=>setDetailTab("details")}>Details</button><button className={detailTab==="raw"?"active":""} onClick={()=>setDetailTab("raw")}>Raw</button></div>
   {detailTab==="details"?<div className="am-detail-scroll">{[["Record Type",selected.kind==="ndr"?"Carrier NDR":"Verified Moderation Event"],["Account Type",pretty(selected.subject_type)],["Account ID",selected.subject_id],["Order ID",selected.order_id],["Order Status",selected.order_status],["Event",pretty(selected.event_code)],["Reason",selected.reason],["Evidence Reference",selected.evidence_ref],["AWB",selected.awb_code],["Shipment Status",selected.current_status],["NDR Classification",pretty(selected.ndr_classification)],["NDR Review Status",pretty(selected.ndr_review_status)],["Buyer Response",selected.ndr_buyer_response],["Proof Reference",selected.ndr_proof_reference],["Evidence Source",selected.ndr_evidence_source],["Created At",date(selected.created_at)],["Last Synced",date(selected.ndr_last_synced_at)]].filter(([,v])=>v!==undefined&&v!==null&&v!=="").map(([k,v])=><div className="am-detail-row" key={String(k)}><span>{k}</span><strong>{String(v)}</strong></div>)}</div>:<pre className="am-raw">{JSON.stringify(selected.kind==="ndr"?selected.ndr_payload:selected,null,2)}</pre>}
   {selected.kind==="ndr"&&<div className="am-detail-note">NDR And RTO Events Are Evidence Only. They Do Not Automatically Create A Customer Or Seller Penalty.</div>}
  </section>}
  {recordOpen&&<section className="am-detail"><header className="am-detail-head"><button className="am-icon-btn" onClick={()=>setRecordOpen(false)} aria-label="Close">‹</button><div className="am-heading"><h1>Record Verified Event</h1><p>Customer / Seller Account Review</p></div></header>
   <div className="am-form-scroll"><p className="am-form-note">Only Record Confirmed Faults With Supporting Evidence. Courier Delays, Valid Refunds, Approved Returns And False Delivery Attempts Must Not Be Penalised.</p>
    <label>Account Type<select value={subjectType} onChange={e=>changeType(e.target.value as "customer"|"seller")}><option value="customer">Customer</option><option value="seller">Seller</option></select></label>
    <label>Order<select value={orderId} onChange={e=>{setOrderId(e.target.value);setSellerId("");}}><option value="">Select Order</option>{available.map(o=><option key={o.id} value={o.id}>#{short(o.id)} · {String(o.payment_method||"").toUpperCase()} · {pretty(o.status)} · {date(o.created_at)}</option>)}</select></label>
    {subjectType==="seller"&&<label>Seller<select value={sellerId||sellers[0]?.id||""} onChange={e=>setSellerId(e.target.value)}><option value="">Select Seller</option>{sellers.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label>}
    <label>Verified Event<select value={eventCode} onChange={e=>setEventCode(e.target.value)}>{(subjectType==="customer"?CUSTOMER:SELLER).map(([v,l])=><option key={v} value={v}>{l}</option>)}</select></label>
    <label>Reason And Verification Notes<textarea rows={4} maxLength={1000} value={reason} onChange={e=>setReason(e.target.value)} placeholder="Describe the confirmed event and why it is attributable to this account."/></label>
    <label>Evidence Reference<input maxLength={500} value={evidence} onChange={e=>setEvidence(e.target.value)} placeholder="Carrier NDR / Proof / Support Case Reference"/></label>
    <p className="am-form-note">Customer: 3 Verified COD Failures Within 90 Days Temporarily Disable COD; 3 Successful COD Deliveries Restore It. Seller: 3 Verified Seller-Fault Events Within 90 Days Pause New Order Intake; 5 Successful Deliveries Restore It.</p>
   </div><footer className="am-form-actions"><button className="am-secondary" onClick={()=>setRecordOpen(false)}>Cancel</button><button onClick={()=>void save()} disabled={saving||loading}>{saving?"Saving…":"Save Verified Event"}</button></footer>
  </section>}
 </div>;
}
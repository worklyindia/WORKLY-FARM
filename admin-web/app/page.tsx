"use client";
import {useEffect,useMemo,useState} from "react";
import AdminModeration from "./admin-moderation";
import ShiprocketEvents from "./shiprocket-events";
import RazorpayReconciliation from "./razorpay-reconciliation";
import {createClient,SupabaseClient} from "@supabase/supabase-js";
type Row=Record<string,any>;
const url=process.env.NEXT_PUBLIC_SUPABASE_URL||"";
const key=process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY||"";
const ADMIN_EMAIL="gohilvishal7600@gmail.com";
const logo="https://bwbzcohfordgshszwggg.supabase.co/storage/v1/object/public/WORKLY%20FARM%20Logo/file_0000000065748207beed521e8824c386.png";
const dataTabs=["orders","return_requests","delivery_assignments","payment_transactions","cod_refund_payouts","customer_support_requests"];
const tabs=["overview","seller-applications","approved-sellers","rejected-sellers","removed-sellers","products","categories","auth-users","top-sellers","shiprocket","shiprocket-events","razorpay-reconciliation","admin-moderation","cod-refunds",...dataTabs];
const dateLabel=(v:any)=>v?new Date(v).toLocaleString("en-IN"):"—";
export default function Home(){
 const [db,setDb]=useState<SupabaseClient|null>(null),[user,setUser]=useState<any>(null);
 const [email,setEmail]=useState(""),[password,setPassword]=useState(""),[tab,setTab]=useState("overview");
 const [data,setData]=useState<Record<string,Row[]>>({}),[categories,setCategories]=useState<Row[]>([]),[authUsers,setAuthUsers]=useState<Row[]>([]);
 const [message,setMessage]=useState(""),[busy,setBusy]=useState(false),[search,setSearch]=useState("");
 const [categoryOpen,setCategoryOpen]=useState(false),[categoryEdit,setCategoryEdit]=useState<Row|null>(null),[categoryName,setCategoryName]=useState(""),[categorySlug,setCategorySlug]=useState(""),[categoryOrder,setCategoryOrder]=useState("0"),[categoryFile,setCategoryFile]=useState<File|null>(null);
 const [sellerDetail,setSellerDetail]=useState<Row|null>(null),[sellerGrowth,setSellerGrowth]=useState<Row|null>(null),[growthRange,setGrowthRange]=useState("30 day");
 const [shipments,setShipments]=useState<Row[]>([]);
 const [chargeDrafts,setChargeDrafts]=useState<Record<string,Row>>({});
 useEffect(()=>{const media=window.matchMedia("(prefers-color-scheme: dark)");const sync=()=>{document.documentElement.dataset.theme=media.matches?"dark":"light";};sync();media.addEventListener("change",sync);return()=>media.removeEventListener("change",sync);},[]);
 useEffect(()=>{if(!url||!key)return;const c=createClient(url,key);setDb(c);c.auth.getSession().then(async({data})=>{if(data.session){if((data.session.user.email||"").toLowerCase()!==ADMIN_EMAIL){await c.auth.signOut();setMessage("This account is not authorised for Workly Mart Admin.");return;}setUser(data.session.user);}});},[]);
 async function load(){
  if(!db||!user)return;setBusy(true);
  try{
   const {data:profile,error:profileError}=await db.from("profiles").select("role").eq("id",user.id).single();
   if(profileError||(user.email||"").toLowerCase()!==ADMIN_EMAIL||profile?.role!=="admin"){setMessage("Admin access restricted to the authorised owner account.");await db.auth.signOut();setUser(null);setBusy(false);return;}
   const [sellers,products,...rest]=await Promise.all([
    db.from("seller_profiles").select("*,profiles!seller_profiles_user_id_fkey(full_name,phone),products(id,name,description,price,unit,available_quantity,status,image_paths,discount_percent,categories(name))").order("created_at",{ascending:false}).limit(500),
    db.from("products").select("*,categories(name),seller_profiles(store_name,logo_url)").order("created_at",{ascending:false}).limit(500),
    ...dataTabs.map(t=>db.from(t).select("*").limit(150))
   ]);
   if(sellers.error)throw sellers.error;if(products.error)throw products.error;
   const next:Record<string,Row[]>={seller_profiles:sellers.data??[],products:products.data??[]};
   dataTabs.forEach((t,i)=>{next[t]=rest[i].data??[]});setData(next);
   const {data:shipRows,error:shipError}=await db.from("shiprocket_shipments").select("*,orders(id,status,subtotal,created_at,delivery_address)").order("created_at",{ascending:false}).limit(300);
   if(shipError)throw shipError;setShipments(shipRows??[]);
   const {data:cats,error:catError}=await db.from("categories").select("*").order("sort_order");
   if(catError)throw catError;setCategories(cats??[]);
   const {data:ranked,error:rankError}=await db.rpc("get_admin_seller_performance");
   if(!rankError)next["top-sellers"]=ranked??[];
   setData({...next});
  }catch(e:any){setMessage(e?.message||"Could not load Admin data.");}
  finally{setBusy(false);}
 }
 useEffect(()=>{void load()},[db,user]);
 async function signIn(){if(!db)return;if(email.trim().toLowerCase()!==ADMIN_EMAIL){setMessage("Only the authorised owner email can sign in here.");return;}setBusy(true);const {data,error}=await db.auth.signInWithPassword({email:email.trim(),password});if(error)setMessage(error.message);else if((data.user.email||"").toLowerCase()!==ADMIN_EMAIL){await db.auth.signOut();setMessage("This account is not authorised for Workly Mart Admin.");}else setUser(data.user);setBusy(false);}
 async function logout(){await db?.auth.signOut();setUser(null);setData({});setAuthUsers([]);}
 async function update(table:string,id:string,patch:Row){if(!db)return;setBusy(true);const {error}=await db.from(table).update(patch).eq("id",id);setMessage(error?.message??"Updated successfully.");await load();}
 async function loadAuthUsers(){if(!db)return;setBusy(true);const {data,error}=await db.functions.invoke("admin-auth-users",{body:{action:"list"}});if(error){setMessage(error.message);setBusy(false);return;}if(data?.error){setMessage(data.error);setBusy(false);return;}setAuthUsers(data?.users??[]);setBusy(false);}
 async function removeSeller(s:Row){if(!db||!window.confirm("Remove this seller? Products will be hidden and re-application blocked for 30 days. Order-linked products will be retained for history."))return;setBusy(true);const {data,error}=await db.rpc("admin_remove_seller",{p_seller_id:s.id});setMessage(error?.message??("Seller removed. Re-apply after "+dateLabel(data)));setSellerDetail(null);await load();}
 async function deleteProduct(p:Row){if(!db||!window.confirm("Delete this product? If it has order history it will be archived instead."))return;setBusy(true);const {data,error}=await db.rpc("admin_delete_product",{p_product_id:p.id});if(error)setMessage(error.message);else setMessage(data===true?"Product deleted.":"Product has order history and was archived.");await load();}
 async function editProduct(p:Row){if(!db)return;const name=window.prompt("Product name",p.name||"");if(name===null)return;const price=window.prompt("Price (INR)",String(p.price??""));if(price===null)return;const stock=window.prompt("Available stock",String(p.available_quantity??""));if(stock===null)return;const n=Number(price),q=Number(stock);if(!name.trim()||!Number.isFinite(n)||n<0||!Number.isFinite(q)||q<0){setMessage("Enter a valid product name, price and stock.");return;}await update("products",p.id,{name:name.trim(),price:n,available_quantity:q});}
 function openCategory(c?:Row){setCategoryOpen(true);setCategoryEdit(c??null);setCategoryName(c?.name??"");setCategorySlug(c?.slug??"");setCategoryOrder(String(c?.sort_order??0));setCategoryFile(null);}
 async function saveCategory(){if(!db||!categoryName.trim())return;setBusy(true);try{let imageUrl=categoryEdit?.image_url??null;if(categoryFile){const uid=user.id;if(categoryFile.size>5*1024*1024)throw new Error("Image is too large. Maximum allowed size is 5 MB.");const {data:uploaded,error:uploadError}=await db.functions.invoke("secure-media-upload",{body:new Uint8Array(await categoryFile.arrayBuffer()),headers:{"x-media-purpose":"category-logo","Content-Type":"application/octet-stream"}});if(uploadError)throw uploadError;if(uploaded?.error)throw new Error(uploaded.error);imageUrl=uploaded?.url;if(!imageUrl)throw new Error("Secure upload did not return a category logo URL.");}const slug=categorySlug.trim()||categoryName.trim().toLowerCase().replace(/[^a-z0-9]+/g,"-").replace(/^-|-$/g,"");const values={name:categoryName.trim(),slug,sort_order:Number(categoryOrder)||0,image_url:imageUrl,is_active:true};const result=categoryEdit?await db.from("categories").update(values).eq("id",categoryEdit.id):await db.from("categories").insert(values);if(result.error)throw result.error;setMessage("Category saved. App and website category lists use this live catalogue.");setCategoryEdit(null);setCategoryOpen(false);setCategoryFile(null);await load();}catch(e:any){setMessage(e?.message||"Category save failed.");}finally{setBusy(false);}}
 async function deleteCategory(c:Row){if(!db||!window.confirm("Delete category "+c.name+"? Products already linked to it may prevent deletion."))return;const {error}=await db.from("categories").delete().eq("id",c.id);setMessage(error?.message??"Category deleted.");await load();}
 async function reconcileCharge(sh:Row){
  if(!db)return;
  const draft=chargeDrafts[sh.id]??{};
  const amount=Number(draft.delivery_charge);
  const invoiceRef=String(draft.invoice_ref??"").trim();
  if(!invoiceRef||draft.delivery_charge===undefined||draft.delivery_charge===""||!Number.isFinite(amount)||amount<0){setMessage("Enter the Shiprocket invoice reference and actual billed charge.");return;}
  if(!window.confirm("Verify invoice "+invoiceRef+" and debit ₹"+amount.toFixed(2)+" from this seller wallet? This cannot be undone here."))return;
  setBusy(true);setMessage("");
  try{
   const {data,error}=await db.functions.invoke("shiprocket-charge-reconcile",{body:{
    shipment_id:sh.id,invoice_ref:invoiceRef,delivery_charge:amount,
    freight:draft.freight,tax:draft.tax,cod:draft.cod,other:draft.other,note:draft.note
   }});
   if(error)throw error;if(data?.error)throw new Error(data.error);
   setMessage("Verified invoice charge saved. Seller wallet settlement completed.");
   await load();
  }catch(e:any){setMessage(e?.message||"Invoice reconciliation failed.");}
  finally{setBusy(false);}
 }
 function setChargeDraft(id:string,key:string,value:string){
  setChargeDrafts(prev=>({...prev,[id]:{...(prev[id]??{}),[key]:value}}));
 }
 async function shiprocketAction(orderId:string,action:"create_shipment"|"refresh_tracking"|"request_pickup"){
  if(!db)return;setBusy(true);setMessage("");
  try{const {data,error}=await db.functions.invoke("shiprocket-api",{body:{action,order_id:orderId}});
   if(error)throw error;if(data?.error)throw new Error(data.error);
   setMessage(action==="create_shipment"?"Seller-wise Shiprocket shipments created where pickup locations are verified.":action==="request_pickup"?"Pickup request sent to Shiprocket.":"Tracking refreshed.");
   await load();
  }catch(e:any){setMessage(e?.message||"Shiprocket action failed.");}
  finally{setBusy(false);}
 }
 async function reviewCodRefund(r:Row,status:"paid"|"rejected"){
  if(!db)return;
  let utr:string|null=null;
  if(status==="paid"){
   utr=window.prompt("Enter the UPI transaction reference or bank UTR after completing the transfer:","")?.trim()||null;
   if(!utr){setMessage("UTR is required to mark the refund paid.");return;}
   if(!window.confirm("Confirm COD remittance has been received and ₹"+Number(r.amount).toFixed(2)+" has actually been transferred to the customer's saved bank / UPI destination? Seller wallet(s) will be debited."))return;
  }else if(!window.confirm("Reject this COD refund payout request?"))return;
  setBusy(true);setMessage("");
  try{
   const {error}=await db.rpc("admin_review_cod_refund_payout",{p_payout_id:r.id,p_status:status,p_utr_reference:utr,p_admin_note:status==="rejected"?"Rejected by Admin":null,p_cod_remittance_verified:status==="paid"});
   if(error)throw error;
   setMessage(status==="paid"?"COD Refund Marked Paid. Seller Wallet Debit And UTR Recorded.":"COD Refund Request Rejected.");
   await load();
  }catch(e:any){setMessage(e?.message||"COD refund review failed.");}
  finally{setBusy(false);}
 }
 async function loadSellerGrowth(s:Row,range:string){if(!db)return;setGrowthRange(range);const days:Record<string,number>={"Today":0,"7 day":7,"30 day":30,"6 Month":180,"12 Month":365};const since=new Date();if(range==="Today")since.setHours(0,0,0,0);else since.setDate(since.getDate()-(days[range]??30));const {data,error}=await db.rpc("admin_get_seller_sales_summary",{p_seller_id:s.id,p_since:since.toISOString()});if(error){setMessage(error.message);return;}setSellerGrowth(Array.isArray(data)?data[0]??{}:data??{});}
 const filtered=(rows:Row[])=>rows.filter(r=>JSON.stringify([r.store_name,r.owner_name,r.name,r.email,r.phone,r.status,r.verification_status,r.subject,r.description,r.customer_id,r.order_id,r.category]).toLowerCase().includes(search.toLowerCase()));
 const sellers=data.seller_profiles??[];
 const sellerRows=tab==="seller-applications"?sellers.filter(s=>s.verification_status==="pending"):tab==="approved-sellers"?sellers.filter(s=>s.verification_status==="approved"&&s.is_suspended!==true):tab==="rejected-sellers"?sellers.filter(s=>s.verification_status==="rejected"&&s.is_suspended!==true):sellers.filter(s=>s.is_suspended===true);
 const title=(v:string)=>v.replaceAll("-"," ").replaceAll("_"," ");
 if(!url||!key)return <main className="wrap"><h1>WORKLY MART Admin</h1><p>Configure Supabase URL and publishable key in Vercel environment variables.</p></main>;
 if(!user)return <main className="login"><section className="panel"><img src={logo} alt="WORKLY MART logo" width="76" height="76" style={{objectFit:"contain"}}/><h1>WORKLY MART</h1><p>Admin Dashboard</p><input placeholder="Admin email" value={email} onChange={e=>setEmail(e.target.value)}/><input placeholder="Password" type="password" value={password} onChange={e=>setPassword(e.target.value)}/><button disabled={busy} onClick={signIn}>Sign in</button><small>{message}</small><p><a href="/legal" style={{color:"var(--accent,#176b3a)",fontWeight:700}}>Legal & Policies</a></p></section></main>;
 const codRefundPanel = (
  <section className="panel">
   <h2>COD Refund Payouts</h2>
   <p>Verify COD remittance and complete the UPI / bank transfer before marking a payout paid. The seller wallet is debited only after the UTR is recorded.</p>
   <div className="table">
    {(data.cod_refund_payouts??[]).map(r=>(
     <article className="record" key={r.id}>
      <div>
       <b>Order #{String(r.order_id).slice(0,8)} · ₹{Number(r.amount).toFixed(2)}</b>
       <p>Customer: {r.customer_id} · Status: {r.status} · {dateLabel(r.created_at)}</p>
       <p>{r.upi_id ? "UPI: "+r.upi_id : "Bank: "+(r.account_holder||"")+" · "+(r.bank_name||"")+" · A/C "+(r.account_number||"")+" · IFSC "+(r.ifsc_code||"")}</p>
       {r.utr_reference ? <small>UTR: {r.utr_reference}</small> : null}
      </div>
      {r.status==="pending" ? <div className="actions">
       <button disabled={busy} onClick={()=>void reviewCodRefund(r,"paid")}>Mark Paid</button>
       <button className="danger" disabled={busy} onClick={()=>void reviewCodRefund(r,"rejected")}>Reject</button>
      </div> : null}
     </article>
    ))}
    {(data.cod_refund_payouts??[]).length===0 ? <p>No COD refund payout requests.</p> : null}
   </div>
  </section>
 );
 const supportRequestsPanel = (
  <section className="panel">
   <div className="section-head"><div><h2>Customer Support & Grievances</h2><p>Review customer complaints, provide a written response and track resolution.</p></div><button className="light" onClick={()=>void load()}>Refresh</button></div>
   <input placeholder="Search ticket, customer, order or subject…" value={search} onChange={e=>setSearch(e.target.value)}/>
   <div className="table">
    {filtered(data.customer_support_requests??[]).map(r=>(
     <article className="record" key={r.id}>
      <div style={{width:"100%"}}>
       <b>{r.subject}</b>
       <p>Ticket #{String(r.id).slice(0,8)} · {r.category} · {r.status}</p>
       <p>Customer: {r.customer_id} · Order: {r.order_id||"Not Linked"} · {dateLabel(r.created_at)}</p>
       <p style={{whiteSpace:"pre-wrap"}}>{r.description}</p>
       {r.admin_response&&<p><b>Previous Response:</b> {r.admin_response}</p>}
      </div>
      <div className="actions">
       <button className="light" disabled={busy} onClick={()=>{const response=window.prompt("Write a customer-visible response:",r.admin_response||"");if(response===null)return;if(response.trim().length<3){setMessage("Enter A Clear Support Response.");return;}void update("customer_support_requests",r.id,{admin_response:response.trim(),status:"in_progress",updated_at:new Date().toISOString()});}}>Reply</button>
       <button disabled={busy} onClick={()=>void update("customer_support_requests",r.id,{status:"resolved",resolved_at:new Date().toISOString(),updated_at:new Date().toISOString()})}>Resolve</button>
       <button className="light" disabled={busy} onClick={()=>void update("customer_support_requests",r.id,{status:"waiting_customer",updated_at:new Date().toISOString()})}>Waiting</button>
      </div>
     </article>
    ))}
    {(data.customer_support_requests??[]).length===0&&<p>No Customer Support Requests.</p>}
   </div>
  </section>
 );
 return <main className="wrap">
  <header><div className="brand"><img src={logo} alt="WORKLY MART logo" width="48" height="48" style={{objectFit:"contain"}}/><div><h1>WORKLY MART</h1><p>Marketplace administration</p></div></div><div className="head-actions"><button className="light" onClick={load} disabled={busy}>Refresh</button><button className="light" onClick={logout}>Sign out</button></div></header>
  <nav>{tabs.map(t=><button key={t} className={tab===t?"active":""} onClick={()=>{setTab(t);setSearch("");if(t==="auth-users"&&authUsers.length===0)void loadAuthUsers();}}>{t==="admin-moderation"?"Admin Moderation":t==="customer_support_requests"?"Support Requests":t==="razorpay-reconciliation"?"Razorpay Reconciliation":title(t)}</button>)}</nav>
  {message&&<p className="notice">{message}</p>}{busy&&<p>Loading…</p>}
  {tab==="overview"?<section className="cards">{["seller_profiles","products",...dataTabs].map(t=><article className="panel" key={t}><span>{title(t)}</span><strong>{data[t]?.length??0}</strong></article>)}</section>:
  ["seller-applications","approved-sellers","rejected-sellers","removed-sellers"].includes(tab)?<section className="panel"><h2>{title(tab)}</h2><input placeholder="Search seller, owner, phone…" value={search} onChange={e=>setSearch(e.target.value)}/><div className="table">{filtered(sellerRows).map(s=>{const ps=s.products??[];const cats=Array.from(new Set(ps.map((p:Row)=>p.categories?.name).filter(Boolean)));return <article className="record" key={s.id}><div className="seller-record"><img className="seller-logo" src={s.logo_url||""} alt="" onError={e=>{e.currentTarget.style.visibility="hidden"}}/><div><b>{s.store_name}</b><p>{s.owner_name} • {s.district||""}, {s.state||""}</p><small>{s.profiles?.phone||"No phone"} • {s.verification_status}{s.is_suspended?" • Removed":""}</small><p>Categories: {cats.length?cats.join(", "):"No products/categories"} · {ps.length} products</p><small>{ps.slice(0,5).map((p:Row)=>p.name).join(" • ")}</small></div></div><div className="actions"><button className="light" onClick={()=>{setSellerDetail(s);setSellerGrowth(null);void loadSellerGrowth(s,"30 day");}}>Details / Growth</button>{s.verification_status==="pending"&&<><button onClick={()=>update("seller_profiles",s.id,{verification_status:"approved"})}>Approve</button><button className="danger" onClick={()=>update("seller_profiles",s.id,{verification_status:"rejected"})}>Reject</button></>}{s.verification_status==="rejected"&&!s.is_suspended&&<button onClick={()=>update("seller_profiles",s.id,{verification_status:"approved"})}>Approve</button>}{s.verification_status==="approved"&&!s.is_suspended&&<button className="danger" onClick={()=>void removeSeller(s)}>Remove 30 days</button>}</div></article>})}{filtered(sellerRows).length===0&&<p>No sellers in this list.</p>}</div></section>:
  tab==="products"?<section className="panel"><h2>Product moderation</h2><input placeholder="Search products…" value={search} onChange={e=>setSearch(e.target.value)}/><div className="table">{filtered(data.products??[]).map(p=><article className="record" key={p.id}><div className="seller-record">{p.image_paths?.[0]&&<img className="product-thumb" src={p.image_paths[0]} alt=""/>}<div><b>{p.name}</b><p className="seller-record"><img className="seller-logo" src={p.seller_profiles?.logo_url||""} alt="" onError={e=>{e.currentTarget.style.visibility="hidden"}}/>{p.seller_profiles?.store_name||"Seller"} • {p.categories?.name||"Uncategorised"} • ₹{p.price}/{p.unit}</p><small>Status: {p.status} • Stock: {p.available_quantity??"—"}</small></div></div><div className="actions">{p.status==="pending_review"&&<><button onClick={()=>update("products",p.id,{status:"active"})}>Publish</button><button className="danger" onClick={()=>update("products",p.id,{status:"rejected"})}>Reject</button></>}<button className="light" onClick={()=>void editProduct(p)}>Edit</button><button className="danger" onClick={()=>void deleteProduct(p)}>Delete</button></div></article>)}{(data.products??[]).length===0&&<p>No products found.</p>}</div></section>:
  tab==="categories"?<section className="panel"><div className="section-head"><div><h2>Category Management</h2><p>One live category catalogue shared by the app and website.</p></div><button onClick={()=>openCategory()}>Add category</button></div><div className="table">{categories.map(c=><article className="record" key={c.id}><div className="seller-record">{c.image_url?<img className="seller-logo" src={c.image_url} alt=""/>:<span className="seller-logo placeholder">🌱</span>}<div><b>{c.name}</b><p>/{c.slug} · Order {c.sort_order} · {c.is_active?"Active":"Hidden"}</p></div></div><div className="actions"><button className="light" onClick={()=>openCategory(c)}>Edit / Logo</button><button className="danger" onClick={()=>void deleteCategory(c)}>Delete</button></div></article>)}</div>{categoryOpen?<div className="panel editor"><h3>{categoryEdit?"Edit category":"Add category"}</h3><input placeholder="Category name" value={categoryName} onChange={e=>setCategoryName(e.target.value)}/><input placeholder="Slug (optional)" value={categorySlug} onChange={e=>setCategorySlug(e.target.value)}/><input type="number" placeholder="Sort order" value={categoryOrder} onChange={e=>setCategoryOrder(e.target.value)}/><label>Category logo <input type="file" accept="image/*" onChange={e=>setCategoryFile(e.target.files?.[0]??null)}/></label><div className="actions"><button onClick={()=>void saveCategory()} disabled={busy}>Save category</button><button className="light" onClick={()=>{setCategoryOpen(false);setCategoryEdit(null);setCategoryName("");setCategorySlug("");setCategoryFile(null);}}>Cancel</button></div></div>:null}</section>:
  tab==="auth-users"?<section className="panel"><div className="section-head"><div><h2>Auth Users</h2><p>{authUsers.length} registered authentication accounts</p></div><button className="light" onClick={()=>void loadAuthUsers()}>Refresh users</button></div><input placeholder="Search name, email or phone…" value={search} onChange={e=>setSearch(e.target.value)}/><div className="table">{filtered(authUsers).map(u=><article className="record" key={u.id}><div><b>{u.full_name||u.email||u.id}</b><p>{u.email} • {u.phone||"No phone"}</p><small>Joined {dateLabel(u.created_at)} · Last sign-in {dateLabel(u.last_sign_in_at)} · {u.providers?.join(", ")||"Email"}</small></div><span>{u.banned_until?"Banned":"Active"}</span></article>)}</div></section>:
  tab==="shiprocket"?<section className="panel"><div className="section-head"><div><h2>Shiprocket Shipments</h2><p>Create courier shipments, request pickup and refresh courier tracking.</p></div><button className="light" onClick={()=>void load()}>Refresh</button></div>
   <div className="table">{shipments.map(sh=>{const order=sh.orders??{};const draft=chargeDrafts[sh.id]??{};const delivered=["delivered","delivery completed","successfully delivered"].includes(String(sh.current_status||"").toLowerCase());const pending=sh.settlement_status!=="settled";return <article className="record" key={sh.id}><div style={{width:"100%"}}><b>Order #{String(sh.order_id).slice(0,8)}</b><p>{sh.courier_name||"Courier not assigned"} · AWB {sh.awb_code||"Pending"}</p><small>Seller: {sh.seller_id||"—"} · {sh.current_status} · Order ₹{order.subtotal??"—"} · {dateLabel(sh.created_at)}</small>{sh.tracking_url&&<p><a href={sh.tracking_url} target="_blank" rel="noreferrer">Open courier tracking</a></p>}
    <p><b>Wallet settlement:</b> {sh.settlement_status||"pending"} · {sh.delivery_charge==null?"Final charge not verified":"₹"+Number(sh.delivery_charge).toFixed(2)} {sh.delivery_charge_invoice_ref?" · Invoice "+sh.delivery_charge_invoice_ref:""}</p>
    {delivered&&pending?<div className="panel editor" style={{marginTop:12}}><h3>Verify Shiprocket invoice charge</h3><p>Enter the actual bill amount from Shiprocket Invoice / Passbook. Do not enter the pre-shipment estimate.</p>
     <input placeholder="Invoice / bill reference (required)" value={draft.invoice_ref??""} onChange={e=>setChargeDraft(sh.id,"invoice_ref",e.target.value)}/>
     <input type="number" min="0" step="0.01" placeholder="Final billed charge ₹ (required)" value={draft.delivery_charge??""} onChange={e=>setChargeDraft(sh.id,"delivery_charge",e.target.value)}/>
     <div className="actions"><input type="number" min="0" step="0.01" placeholder="Freight ₹ (optional)" value={draft.freight??""} onChange={e=>setChargeDraft(sh.id,"freight",e.target.value)}/><input type="number" min="0" step="0.01" placeholder="Tax ₹ (optional)" value={draft.tax??""} onChange={e=>setChargeDraft(sh.id,"tax",e.target.value)}/><input type="number" min="0" step="0.01" placeholder="COD ₹ (optional)" value={draft.cod??""} onChange={e=>setChargeDraft(sh.id,"cod",e.target.value)}/><input type="number" min="0" step="0.01" placeholder="Other ₹ (optional)" value={draft.other??""} onChange={e=>setChargeDraft(sh.id,"other",e.target.value)}/></div>
     <input placeholder="Notes (optional)" value={draft.note??""} onChange={e=>setChargeDraft(sh.id,"note",e.target.value)}/>
     <button disabled={busy} onClick={()=>void reconcileCharge(sh)}>Verify invoice & settle seller wallet</button>
    </div>:null}
    {sh.delivery_charge_confirmed_at&&<small>Verified {dateLabel(sh.delivery_charge_confirmed_at)} · Source: {sh.delivery_charge_source||"—"}</small>}
   </div><div className="actions">{!sh.shipment_id?<button disabled={busy} onClick={()=>void shiprocketAction(sh.order_id,"create_shipment")}>Create shipment</button>:<><button className="light" disabled={busy} onClick={()=>void shiprocketAction(sh.order_id,"refresh_tracking")}>Refresh tracking</button><button disabled={busy} onClick={()=>void shiprocketAction(sh.order_id,"request_pickup")}>Request pickup</button></>}</div></article>})}
   {shipments.length===0&&<p>No Shiprocket shipments created yet. Orders will appear here after a shipment is created.</p>}</div>
   <h3>Orders waiting for Shiprocket shipment</h3><div className="table">{(data.orders??[]).filter(o=>!shipments.some(sh=>sh.order_id===o.id)).map(o=><article className="record" key={o.id}><div><b>Order #{String(o.id).slice(0,8)}</b><p>₹{o.subtotal} · {o.status} · {dateLabel(o.created_at)}</p></div><button disabled={busy} onClick={()=>void shiprocketAction(o.id,"create_shipment")}>Create shipment</button></article>)}</div>
  </section>:
  tab==="cod-refunds"?codRefundPanel:
  tab==="customer_support_requests"?supportRequestsPanel:
  tab==="shiprocket-events"?<ShiprocketEvents db={db!} onBack={()=>setTab("overview")}/>:
  tab==="razorpay-reconciliation"?<RazorpayReconciliation db={db!} onBack={()=>setTab("overview")}/>:
  tab==="admin-moderation"?<AdminModeration db={db!} onBack={()=>setTab("overview")}/>:
  tab==="top-sellers"?<section className="panel"><h2>Top sellers</h2>{(data["top-sellers"]??[]).map(s=><article className="record" key={s.seller_id}><div><b>{s.store_name}</b><p>{s.active_products} active products · {s.delivered_orders} delivered orders</p></div><strong>₹{Number(s.gross_sales??0).toLocaleString("en-IN")}</strong></article>)}</section>:
  <section className="panel"><h2>{title(tab)}</h2><div className="table">{(data[tab]??[]).map(r=><article className="record" key={r.id}><div><b>{r.order_id||r.provider_order_id||r.id}</b><p>{r.status||r.payment_status||r.created_at}</p><small>{r.phone||r.reason||r.provider||r.customer_id||""}</small></div>{tab==="return_requests"&&r.status==="requested"&&<div className="actions"><button onClick={()=>update(tab,r.id,{status:"approved"})}>Approve</button><button className="danger" onClick={()=>update(tab,r.id,{status:"rejected"})}>Reject</button></div>}</article>)}</div></section>}
  {sellerDetail&&<div className="modal-backdrop" onClick={()=>setSellerDetail(null)}><section className="panel modal" onClick={e=>e.stopPropagation()}><div className="section-head"><div className="seller-record"><img className="seller-logo" src={sellerDetail.logo_url||""} alt=""/><div><h2>{sellerDetail.store_name}</h2><p>{sellerDetail.owner_name} · {sellerDetail.district}, {sellerDetail.state}</p></div></div><button className="light" onClick={()=>setSellerDetail(null)}>Close</button></div><h3>Sales & Growth</h3><div className="actions">{["Today","7 day","30 day","6 Month","12 Month"].map(r=><button className={growthRange===r?"":"light"} key={r} onClick={()=>void loadSellerGrowth(sellerDetail,r)}>{r}</button>)}</div>{sellerGrowth&&<div className="cards"><article className="panel"><span>Gross sales · {growthRange}</span><strong>₹{Number(sellerGrowth.gross_sales??0).toLocaleString("en-IN")}</strong></article><article className="panel"><span>Delivered orders</span><strong>{sellerGrowth.delivered_orders??0}</strong></article></div>}<h3>Shiprocket pickup contact</h3><p>{sellerDetail.pickup_contact_name||sellerDetail.owner_name||"—"} · {sellerDetail.pickup_phone||"No phone"} · {sellerDetail.pickup_email||"No email"}</p><p>{[sellerDetail.pickup_address_line1,sellerDetail.pickup_address_line2,sellerDetail.pickup_landmark,sellerDetail.pickup_city,sellerDetail.pickup_district,sellerDetail.pickup_state,sellerDetail.pickup_pincode].filter(Boolean).join(", ")||"Pickup address not added"}</p><p>Shiprocket pickup location: {sellerDetail.shiprocket_pickup_location_name||"Not registered"} · {sellerDetail.pickup_address_verified?"Verified":"Not verified"}</p><h3>Seller products</h3>{(sellerDetail.products??[]).map((p:Row)=><p key={p.id}>{p.name} · ₹{p.price}/{p.unit} · {p.status}</p>)}</section></div>}
  <footer>Admin-only • Auth Users loaded through a server-side privileged function • Supabase RLS enforced</footer>
 </main>;
}

"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";

type Row = Record<string, any>;
const dateLabel = (value: any) => value ? new Date(value).toLocaleString("en-IN") : "—";
const shortId = (value: any) => String(value || "").slice(0, 8);
const customerEvents = [
  ["customer_cod_refusal", "Customer Refused COD Delivery"],
  ["customer_unavailable", "Customer Unavailable For COD Delivery"],
] as const;
const sellerEvents = [
  ["seller_wrong_item", "Seller Sent Wrong Item"],
  ["seller_quality_failure", "Verified Seller Product Quality Failure"],
  ["seller_no_dispatch", "Seller Failed To Dispatch"],
] as const;

export default function AdminModeration({ db }: { db: SupabaseClient }) {
  const [orders, setOrders] = useState<Row[]>([]);
  const [history, setHistory] = useState<Row[]>([]);
  const [orderId, setOrderId] = useState("");
  const [subjectType, setSubjectType] = useState<"customer" | "seller">("customer");
  const [sellerId, setSellerId] = useState("");
  const [eventCode, setEventCode] = useState<string>(customerEvents[0][0]);
  const [reason, setReason] = useState("");
  const [evidence, setEvidence] = useState("");
  const [search, setSearch] = useState("");
  const [historyFilter, setHistoryFilter] = useState("all");
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [message, setMessage] = useState("");

  const load = useCallback(async () => {
    setLoading(true);
    setMessage("");
    try {
      const [orderResult, historyResult] = await Promise.all([
        db.from("orders")
          .select("id,customer_id,payment_method,status,created_at,order_items(seller_id,seller_profiles(store_name)),shiprocket_shipments(awb_code,current_status,ndr_reason,ndr_payload,ndr_review_status,ndr_last_synced_at,ndr_classification,ndr_buyer_response,ndr_proof_reference,ndr_evidence_source)")
          .order("created_at", { ascending: false }).limit(150),
        db.from("marketplace_trust_events").select("*").order("created_at", { ascending: false }).limit(500),
      ]);
      if (orderResult.error) throw orderResult.error;
      if (historyResult.error) throw historyResult.error;
      const nextOrders = (orderResult.data ?? []) as Row[];
      setOrders(nextOrders);
      setHistory((historyResult.data ?? []) as Row[]);
      setOrderId((current) => nextOrders.some((row) => row.id === current) ? current : nextOrders[0]?.id ?? "");
    } catch (error: any) {
      setMessage(error?.message || "Could Not Load Moderation Data. Check Admin Access.");
    } finally {
      setLoading(false);
    }
  }, [db]);

  useEffect(() => { void load(); }, [load]);

  const selectedOrder = orders.find((row) => row.id === orderId) ?? null;
  const sellers = useMemo(() => {
    const unique = new Map<string, string>();
    for (const item of selectedOrder?.order_items ?? []) {
      if (item?.seller_id) unique.set(item.seller_id, item.seller_profiles?.store_name || "Seller");
    }
    return Array.from(unique, ([id, name]) => ({ id, name }));
  }, [selectedOrder]);
  const shipments: Row[] = Array.isArray(selectedOrder?.shiprocket_shipments)
    ? selectedOrder.shiprocket_shipments : selectedOrder?.shiprocket_shipments ? [selectedOrder.shiprocket_shipments] : [];
  const availableOrders = orders.filter((row) =>
    subjectType === "customer" ? row.payment_method === "cod" : (row.order_items ?? []).length > 0
  );
  const selectedEvents = subjectType === "customer" ? customerEvents : sellerEvents;
  const filteredHistory = history.filter((row) => {
    const matchesType = historyFilter === "all" || row.subject_type === historyFilter;
    const haystack = [row.subject_id, row.event_code, row.order_id, row.reason, row.evidence_ref].join(" ").toLowerCase();
    return matchesType && haystack.includes(search.trim().toLowerCase());
  });
  const ndrCount = orders.reduce((total, row) => total + (row.shiprocket_shipments ?? []).filter((s: Row) => !!s.ndr_reason || !!s.ndr_classification).length, 0);

  function changeSubjectType(value: "customer" | "seller") {
    setSubjectType(value);
    setEventCode(value === "customer" ? customerEvents[0][0] : sellerEvents[0][0]);
    setSellerId("");
    const first = orders.find((row) => value === "customer" ? row.payment_method === "cod" : (row.order_items ?? []).length > 0);
    setOrderId(first?.id ?? "");
  }

  async function save() {
    if (!selectedOrder || reason.trim().length < 8 || evidence.trim().length < 3) {
      setMessage("Select An Eligible Order And Enter A Detailed Reason And Evidence Reference.");
      return;
    }
    const subjectId = subjectType === "customer" ? selectedOrder.customer_id : sellerId || sellers[0]?.id;
    if (!subjectId) {
      setMessage("Select The Seller Linked To This Order.");
      return;
    }
    if (!window.confirm("Save This Verified Moderation Event? It Can Affect Automatic Account Protection Rules.")) return;
    setSaving(true);
    setMessage("");
    try {
      const { error } = await db.rpc("admin_record_marketplace_trust_event", {
        p_subject_type: subjectType,
        p_subject_id: subjectId,
        p_order_id: selectedOrder.id,
        p_event_code: eventCode,
        p_reason: reason.trim(),
        p_evidence_ref: evidence.trim(),
      });
      if (error) throw error;
      setReason("");
      setEvidence("");
      setMessage("Verified Event Saved To The Admin Audit Ledger. Automatic Checkout Restrictions Require The Separate Trust Protection Migration To Be Deployed.");
      await load();
    } catch (error: any) {
      setMessage(error?.message || "Could Not Save Event. Check The Order, Evidence, And Duplicate Event Rule.");
    } finally {
      setSaving(false);
    }
  }

  return <section className="panel moderation">
    <div className="section-head">
      <div><h2>Admin Moderation</h2><p>Review Carrier NDR Evidence, Record Verified Customer Or Seller Faults, And Audit Previous Decisions.</p></div>
      <button className="light" onClick={() => void load()} disabled={loading || saving}>Refresh</button>
    </div>
    {message && <p className="notice">{message}</p>}
    <div className="cards moderation-stats">
      <article className="panel"><span>Orders Reviewed</span><strong>{orders.length}</strong></article>
      <article className="panel"><span>Carrier NDR Cases</span><strong>{ndrCount}</strong></article>
      <article className="panel"><span>Verified Events</span><strong>{history.length}</strong></article>
    </div>
    <div className="moderation-grid">
      <div className="panel moderation-section">
        <h3>Carrier NDR Evidence</h3>
        <p>Carrier NDR Reasons Are Synced Automatically When An Undelivered Tracking Event Arrives. Review The Carrier Reason And Supporting Data Before Recording Any Customer Fault. An NDR Or RTO Status Alone Never Creates A Penalty.</p>
        {loading ? <p>Loading Orders…</p> : !selectedOrder ? <p>No Orders Available.</p> : shipments.length === 0 ? <p>No Carrier Shipment Or NDR Data Is Available For This Order.</p> : shipments.map((shipment, index) => {
          const payload = shipment.ndr_payload && typeof shipment.ndr_payload === "object" ? shipment.ndr_payload : {};
          const entries = Array.isArray(payload.history) ? payload.history : [];
          const latest = entries.length && typeof entries[entries.length - 1] === "object" ? entries[entries.length - 1] : {};
          const buyerResponse = shipment.ndr_buyer_response || latest.sms_response || latest.customer_response;
          const proof = shipment.ndr_proof_reference || latest.proof_recording || latest.proof_image;
          return <article className="record ndr-record" key={shipment.awb_code || index}>
            <div><b>AWB: {shipment.awb_code || "Not Available"}</b>
              <p>Shipment Status: {shipment.current_status || "Unknown"} · NDR Reason: {shipment.ndr_reason || "Not Returned By Carrier"}</p>
              <small>Triage: {String(shipment.ndr_classification || "Unknown").replaceAll("_", " ").toUpperCase()} · Review: {shipment.ndr_review_status || "Not Synced"}</small>
              <small>Buyer Response: {buyerResponse || "Not Provided"} · Proof: {proof || "Not Provided"}</small>
              <small>Evidence Source: {shipment.ndr_evidence_source || "Not Available"} · Last Synced: {dateLabel(shipment.ndr_last_synced_at)}</small>
            </div>
          </article>;
        })}
      </div>
      <div className="panel moderation-section">
        <h3>Record A Verified Event</h3>
        <p>Only Confirmed Customer-Side COD Failures Or Confirmed Seller Faults. Valid Refunds, Returns, Courier Delays, Fake Delivery Attempts, And Courier Failures Must Not Be Recorded.</p>
        <label>Account Type<select value={subjectType} onChange={(event) => changeSubjectType(event.target.value as "customer" | "seller")}><option value="customer">Customer</option><option value="seller">Seller</option></select></label>
        <label>Order<select value={orderId} onChange={(event) => { setOrderId(event.target.value); setSellerId(""); }}><option value="">Select Order</option>{availableOrders.map((row) => <option key={row.id} value={row.id}>#{shortId(row.id)} · {String(row.payment_method || "").toUpperCase()} · {row.status} · {dateLabel(row.created_at)}</option>)}</select></label>
        {subjectType === "seller" && <label>Seller<select value={sellerId || sellers[0]?.id || ""} onChange={(event) => setSellerId(event.target.value)}><option value="">Select Seller</option>{sellers.map((seller) => <option key={seller.id} value={seller.id}>{seller.name}</option>)}</select></label>}
        <label>Verified Event<select value={eventCode} onChange={(event) => setEventCode(event.target.value)}>{selectedEvents.map(([value, label]) => <option key={value} value={value}>{label}</option>)}</select></label>
        <label>Reason And Verification Notes<textarea rows={3} maxLength={1000} value={reason} onChange={(event) => setReason(event.target.value)} placeholder="Describe the confirmed event and why it is attributable to this account."/></label>
        <label>Evidence Reference<input value={evidence} maxLength={500} onChange={(event) => setEvidence(event.target.value)} placeholder="Carrier NDR / Proof / Support Case Reference"/></label>
        <button onClick={() => void save()} disabled={saving || loading || !selectedOrder}>{saving ? "Saving…" : "Save Verified Event"}</button>
        <small>Customer: 3 Verified COD Failures Within 90 Days Temporarily Disable COD; 3 Successful COD Deliveries Restore It. Seller: 3 Verified Seller-Fault Events Within 90 Days Pause New Order Intake; 5 Successful Deliveries Restore It.</small>
      </div>
    </div>
    <div className="moderation-history">
      <div className="section-head"><div><h3>Verified Event History</h3><p>Admin audit trail for all saved moderation decisions.</p></div>
        <select value={historyFilter} onChange={(event) => setHistoryFilter(event.target.value)}><option value="all">All Accounts</option><option value="customer">Customers</option><option value="seller">Sellers</option></select>
      </div>
      <input placeholder="Search account, event, order or evidence…" value={search} onChange={(event) => setSearch(event.target.value)}/>
      {loading ? <p>Loading Event History…</p> : filteredHistory.length === 0 ? <p>No Verified Events Match This Filter.</p> : filteredHistory.map((row) => <article className="record" key={row.id}>
        <div><b>{String(row.subject_type).toUpperCase()} · {shortId(row.subject_id)} · {String(row.event_code).replaceAll("_", " ")}</b>
          <p>Order #{shortId(row.order_id)} · {row.order_status || "Unknown Status"} · {dateLabel(row.created_at)}</p>
          <small>{row.reason} · Evidence: {row.evidence_ref}</small>
        </div><span>{String(row.subject_type).toUpperCase()}</span>
      </article>)}
    </div>
  </section>;
}

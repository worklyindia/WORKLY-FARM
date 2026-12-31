-- Backfill Pending Sales history for orders that existed before the event ledger.
INSERT INTO public.seller_wallet_pending_sales_events(
  seller_id,order_id,event_type,amount,description,reference_key
)
SELECT oi.seller_id,oi.order_id,'credit',
       round((oi.quantity * oi.unit_price)::numeric,2),
       'Pending Sale Added',
       'pending:'||oi.id::text||':sale-credit'
FROM public.order_items oi
JOIN public.orders o ON o.id=oi.order_id
WHERE oi.seller_id IS NOT NULL
  AND oi.quantity > 0
  AND oi.unit_price > 0
  AND lower(coalesce(o.payment_status,'')) IN ('paid','captured','completed','success')
ON CONFLICT(reference_key) DO NOTHING;

INSERT INTO public.seller_wallet_pending_sales_events(
  seller_id,order_id,event_type,amount,description,reference_key
)
SELECT oi.seller_id,oi.order_id,'debit',
       round((oi.quantity * oi.unit_price)::numeric,2),
       'Pending Sale Reversed - Order Cancelled Before Courier Handover',
       'pending:'||oi.id::text||':sale-reversal'
FROM public.order_items oi
JOIN public.orders o ON o.id=oi.order_id
WHERE oi.seller_id IS NOT NULL
  AND oi.quantity > 0
  AND oi.unit_price > 0
  AND lower(o.status::text) IN ('cancelled','canceled')
  AND NOT EXISTS (
    SELECT 1 FROM public.shiprocket_shipments s
    WHERE s.order_id=o.id
      AND (
        lower(coalesce(s.current_status,'')) LIKE '%picked up%'
        OR lower(coalesce(s.current_status,'')) LIKE '%pickup completed%'
        OR lower(coalesce(s.current_status,'')) LIKE '%in transit%'
        OR lower(coalesce(s.current_status,'')) LIKE '%shipment collected%'
        OR lower(coalesce(s.current_status,''))='shipped'
      )
  )
  AND EXISTS (
    SELECT 1 FROM public.seller_wallet_pending_sales_events e
    WHERE e.reference_key='pending:'||oi.id::text||':sale-credit'
  )
ON CONFLICT(reference_key) DO NOTHING;

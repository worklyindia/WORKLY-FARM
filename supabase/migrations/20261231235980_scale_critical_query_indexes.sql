-- Targeted indexes for high-frequency seller, order, refund, support and webhook access paths.
-- These indexes are additive and preserve all existing constraints and RLS rules.
create index if not exists idx_seller_wallet_holds_seller_status_release
  on public.seller_wallet_holds (seller_id, status, release_at);
create index if not exists idx_seller_wallet_holds_order
  on public.seller_wallet_holds (order_id);
create index if not exists idx_seller_wallet_pending_sales_order_created
  on public.seller_wallet_pending_sales_events (order_id, created_at desc);
create index if not exists idx_order_refund_requests_customer_created
  on public.order_refund_requests (customer_id, created_at desc);
create index if not exists idx_order_refund_requests_status_created
  on public.order_refund_requests (status, created_at desc);
create index if not exists idx_refund_transactions_order_created
  on public.refund_transactions (order_id, created_at desc);
create index if not exists idx_orders_status_created
  on public.orders (status, created_at desc);
create index if not exists idx_customer_support_order_created
  on public.customer_support_requests (order_id, created_at desc);
create index if not exists idx_customer_support_status_created
  on public.customer_support_requests (status, created_at desc);
create index if not exists idx_delivery_quotes_customer_created
  on public.delivery_quotes (customer_id, created_at desc);
create index if not exists idx_seller_fulfillment_charges_shipment_created
  on public.seller_fulfillment_charges (shipment_id, created_at desc);
create index if not exists idx_seller_order_fulfillments_seller_status_updated
  on public.seller_order_fulfillments (seller_id, status, updated_at desc);
create index if not exists idx_shiprocket_webhook_events_shipment_received
  on public.shiprocket_webhook_events (shipment_id, received_at desc);
create index if not exists idx_shiprocket_webhook_events_return_received
  on public.shiprocket_webhook_events (return_id, received_at desc);
create index if not exists idx_shiprocket_webhook_events_order_received
  on public.shiprocket_webhook_events (order_id, received_at desc);

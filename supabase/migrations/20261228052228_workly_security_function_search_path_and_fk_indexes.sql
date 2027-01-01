-- Harden SECURITY DEFINER function search paths and add missing FK indexes.
-- SECURITY DEFINER functions remain callable only by authenticated/service roles as required
-- by the app; user/admin-facing functions perform their own auth/ownership checks.

alter function public.admin_cleanup_expired_seller_products() set search_path = '';
alter function public.admin_delete_product(uuid) set search_path = '';
alter function public.admin_get_seller_sales_summary(uuid,timestamptz) set search_path = '';
alter function public.admin_remove_seller(uuid) set search_path = '';
alter function public.get_my_seller_sales_summary(timestamptz) set search_path = '';
alter function public.request_seller_reapplication(text,text,text,text,text) set search_path = '';
alter function public.cleanup_expired_seller_products_job() set search_path = '';

create index if not exists idx_cart_items_product_id on public.cart_items(product_id);
create index if not exists idx_customer_order_cancellation_requests_customer_id on public.customer_order_cancellation_requests(customer_id);
create index if not exists idx_customer_wallet_bank_accounts_customer_id on public.customer_wallet_bank_accounts(customer_id);
create index if not exists idx_customer_wallet_transactions_order_id on public.customer_wallet_transactions(order_id);
create index if not exists idx_customer_wallet_transactions_wallet_id on public.customer_wallet_transactions(wallet_id);
create index if not exists idx_customer_wallet_withdrawals_bank_account_id on public.customer_wallet_withdrawals(bank_account_id);
create index if not exists idx_customer_wallet_withdrawals_customer_id on public.customer_wallet_withdrawals(customer_id);
create index if not exists idx_delivery_assignments_assigned_by on public.delivery_assignments(assigned_by);
create index if not exists idx_delivery_location_updates_partner_id on public.delivery_location_updates(partner_id);
create index if not exists idx_delivery_proofs_order_id on public.delivery_proofs(order_id);
create index if not exists idx_delivery_proofs_partner_id on public.delivery_proofs(partner_id);
create index if not exists idx_order_items_order_id on public.order_items(order_id);
create index if not exists idx_order_items_product_id on public.order_items(product_id);
create index if not exists idx_payment_transactions_customer_id on public.payment_transactions(customer_id);
create index if not exists idx_product_favorites_product_id on public.product_favorites(product_id);
create index if not exists idx_product_reviews_customer_id on public.product_reviews(customer_id);
create index if not exists idx_refund_transactions_payment_transaction_id on public.refund_transactions(payment_transaction_id);
create index if not exists idx_refund_transactions_return_request_id on public.refund_transactions(return_request_id);
create index if not exists idx_return_requests_customer_id on public.return_requests(customer_id);
create index if not exists idx_seller_order_fulfillments_seller_id on public.seller_order_fulfillments(seller_id);
create index if not exists idx_seller_wallet_transactions_shipment_id on public.seller_wallet_transactions(shipment_id);
create index if not exists idx_seller_wallet_transactions_wallet_id on public.seller_wallet_transactions(wallet_id);
create index if not exists idx_shiprocket_shipments_seller_id on public.shiprocket_shipments(seller_id);

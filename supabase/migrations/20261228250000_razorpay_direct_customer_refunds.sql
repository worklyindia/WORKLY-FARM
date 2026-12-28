-- Direct-to-source refunds: customers no longer receive refund credits in an in-app wallet.
alter table public.refund_transactions
  add column if not exists order_id uuid references public.orders(id) on delete restrict,
  add column if not exists order_refund_request_id uuid references public.order_refund_requests(id) on delete restrict,
  add column if not exists cancellation_request_id uuid references public.customer_order_cancellation_requests(id) on delete restrict;

create unique index if not exists refund_transactions_provider_refund_id_unique
  on public.refund_transactions(provider_refund_id)
  where provider_refund_id is not null;

create unique index if not exists refund_transactions_order_request_once
  on public.refund_transactions(order_refund_request_id)
  where order_refund_request_id is not null and status in ('pending','processed');

create unique index if not exists refund_transactions_cancellation_once
  on public.refund_transactions(cancellation_request_id)
  where cancellation_request_id is not null and status in ('pending','processed');

-- Disable new customer wallet withdrawals. Historical ledger rows are retained for audit.
revoke all on function public.request_customer_wallet_withdrawal(uuid,numeric) from public,anon,authenticated;
revoke insert,update,delete on public.customer_wallet_bank_accounts from anon,authenticated;

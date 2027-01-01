-- Backward-compatible timestamp for clients that still select/order
-- seller_order_fulfillments.created_at. Historical values use updated_at
-- because the original creation timestamp was not stored.
alter table public.seller_order_fulfillments
  add column if not exists created_at timestamptz;

update public.seller_order_fulfillments
set created_at = updated_at
where created_at is null;

alter table public.seller_order_fulfillments
  alter column created_at set default now(),
  alter column created_at set not null;

notify pgrst, 'reload schema';

-- Enforce one live or successful Razorpay payment intent per Workly Mart order.
-- Failed attempts remain retryable; created/authorized/captured/refunded intents block
-- a second provider order for the same order.
do $$
begin
  if exists (
    select 1
    from public.payment_transactions
    where provider='razorpay'
      and status in ('created','authorized','captured','partially_refunded','refunded')
    group by order_id
    having count(*) > 1
  ) then
    raise exception 'Duplicate active Razorpay payment intents exist. Reconcile payment_transactions before applying this migration.';
  end if;
end $$;

create unique index if not exists payment_transactions_one_razorpay_intent_per_order
  on public.payment_transactions(order_id)
  where provider='razorpay'
    and status in ('created','authorized','captured','partially_refunded','refunded');

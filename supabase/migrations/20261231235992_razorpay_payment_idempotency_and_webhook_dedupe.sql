-- Durable, single-intent Razorpay payment protection for Workly Mart.
-- Apply only to the dedicated test Supabase project first.

alter table public.orders
  add column if not exists payment_idempotency_key uuid,
  add column if not exists payment_intent_amount_paise bigint,
  add column if not exists payment_intent_status text,
  add column if not exists payment_intent_result jsonb;

create unique index if not exists orders_payment_idempotency_key_unique
  on public.orders(payment_idempotency_key)
  where payment_idempotency_key is not null;

create table if not exists public.razorpay_payment_webhook_events (
  event_id text primary key,
  event_type text not null,
  provider_order_id text,
  provider_payment_id text,
  amount_paise bigint,
  payload jsonb not null,
  processed_at timestamptz not null default now()
);

alter table public.razorpay_payment_webhook_events enable row level security;
revoke all on public.razorpay_payment_webhook_events from public, anon, authenticated;
grant all on public.razorpay_payment_webhook_events to service_role;

create or replace function public.claim_razorpay_payment_intent(
  p_order_id uuid,
  p_user_id uuid,
  p_idempotency_key uuid
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.orders%rowtype;
  v_amount_paise bigint;
  v_existing record;
begin
  if p_order_id is null or p_user_id is null or p_idempotency_key is null then
    return jsonb_build_object('status', 422, 'error', 'Order, customer and payment idempotency key are required.');
  end if;

  select * into v_order
  from public.orders
  where id = p_order_id and customer_id = p_user_id
  for update;

  if not found then
    return jsonb_build_object('status', 404, 'error', 'Order not found.');
  end if;

  if v_order.status = 'cancelled' or lower(coalesce(v_order.payment_status, '')) in ('paid','captured','completed','success','refunded','partially_refunded') then
    return jsonb_build_object('status', 409, 'error', 'This order is already paid, cancelled or settled. Do not pay again.');
  end if;

  v_amount_paise := round(coalesce(v_order.total_amount, v_order.subtotal + coalesce(v_order.delivery_fee, 0)) * 100)::bigint;
  if v_amount_paise < 100 then
    return jsonb_build_object('status', 409, 'error', 'The saved order amount is invalid.');
  end if;

  if v_order.payment_idempotency_key is not null
     and v_order.payment_idempotency_key <> p_idempotency_key then
    return jsonb_build_object('status', 409, 'error', 'This order already has a payment key. Continue with the existing payment; do not start another one.');
  end if;

  if v_order.payment_intent_amount_paise is not null
     and v_order.payment_intent_amount_paise <> v_amount_paise then
    return jsonb_build_object('status', 409, 'error', 'The order amount changed after payment was started. Contact Workly Mart support; do not pay again.');
  end if;

  if v_order.payment_idempotency_key is null then
    update public.orders
      set payment_idempotency_key = p_idempotency_key,
          payment_intent_amount_paise = v_amount_paise,
          payment_intent_status = 'creating'
    where id = p_order_id
    returning * into v_order;
  end if;

  -- Read the current payment state before returning any saved Checkout result.
  select provider_order_id, amount, currency, status
    into v_existing
  from public.payment_transactions
  where order_id = p_order_id and provider = 'razorpay'
    and status in ('created','authorized','captured','partially_refunded','refunded')
  order by created_at desc
  limit 1;

  if found and v_existing.status = 'captured' then
    return jsonb_build_object('status', 409, 'error', 'A payment is already captured for this order. Order confirmation is being reconciled; do not pay again.');
  end if;
  if found and v_existing.status = 'authorized' then
    update public.orders set payment_status = 'checking', payment_intent_status = 'authorized' where id = p_order_id;
    return jsonb_build_object('status', 202, 'checking', true, 'error', 'A payment is already authorized. Confirm its status before trying again; do not pay again.');
  end if;

  if v_order.payment_intent_result is not null
     and coalesce(v_order.payment_intent_result->>'razorpay_order_id', '') <> '' then
    return jsonb_build_object(
      'status', 200,
      'order_id', v_order.id,
      'amount_paise', v_amount_paise,
      'saved_result', v_order.payment_intent_result,
      'reused', true
    );
  end if;

  -- Preserve/recover payment intents created before this migration.
  if found and v_existing.provider_order_id is not null then
    if round(v_existing.amount * 100)::bigint <> v_amount_paise then
      return jsonb_build_object('status', 409, 'error', 'Existing Razorpay amount does not match this order. Manual reconciliation required.');
    end if;
    update public.orders
      set payment_intent_status = case when v_existing.status = 'captured' then 'paid' else 'created' end,
          payment_intent_result = jsonb_build_object(
            'razorpay_order_id', v_existing.provider_order_id,
            'amount', v_amount_paise,
            'currency', coalesce(v_existing.currency, 'INR'),
            'legacy_reused', true
          ),
          payment_status = case when v_existing.status = 'captured' then 'paid' else payment_status end
    where id = p_order_id
    returning * into v_order;

    if v_existing.status = 'captured' then
      return jsonb_build_object('status', 409, 'error', 'A payment is already captured for this order. Order confirmation is being reconciled; do not pay again.');
    end if;
    if v_existing.status = 'authorized' then
      update public.orders set payment_status = 'checking', payment_intent_status = 'authorized' where id = p_order_id;
      return jsonb_build_object('status', 202, 'checking', true, 'error', 'A payment is already authorized. Confirm its status before trying again; do not pay again.');
    end if;

    return jsonb_build_object(
      'status', 200,
      'order_id', v_order.id,
      'amount_paise', v_amount_paise,
      'saved_result', v_order.payment_intent_result,
      'reused', true
    );
  end if;

  return jsonb_build_object(
    'status', 200,
    'order_id', v_order.id,
    'amount_paise', v_amount_paise,
    'reused', false
  );
end;
$$;

create or replace function public.save_razorpay_payment_intent_result(
  p_order_id uuid,
  p_user_id uuid,
  p_idempotency_key uuid,
  p_provider_order_id text,
  p_result jsonb
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare v_order public.orders%rowtype;
begin
  select * into v_order
  from public.orders
  where id = p_order_id and customer_id = p_user_id
  for update;

  if not found or v_order.payment_idempotency_key is distinct from p_idempotency_key then
    raise exception 'Payment intent ownership or idempotency key mismatch';
  end if;

  if v_order.payment_intent_result is not null
     and coalesce(v_order.payment_intent_result->>'razorpay_order_id','') <> p_provider_order_id then
    raise exception 'A different Razorpay order is already saved for this Workly order';
  end if;

  update public.orders
    set payment_intent_result = p_result,
        payment_intent_status = 'created',
        payment_status = case when payment_status = 'checking' then 'pending' else payment_status end
  where id = p_order_id;

  return jsonb_build_object('saved', true);
end;
$$;

create or replace function public.mark_razorpay_payment_checking(
  p_order_id uuid,
  p_user_id uuid,
  p_idempotency_key uuid
) returns void
language sql
security definer
set search_path = ''
as $$
  update public.orders
  set payment_status = 'checking',
      payment_intent_status = 'checking'
  where id = p_order_id
    and customer_id = p_user_id
    and payment_idempotency_key = p_idempotency_key
    and payment_status not in ('paid','refunded','partially_refunded');
$$;

create or replace function public.apply_razorpay_payment_event(
  p_event_id text,
  p_event_type text,
  p_provider_order_id text,
  p_provider_payment_id text,
  p_amount_paise bigint,
  p_currency text,
  p_payload jsonb
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tx public.payment_transactions%rowtype;
  v_inserted integer;
begin
  if coalesce(p_event_id,'') = '' or coalesce(p_provider_order_id,'') = ''
     or coalesce(p_provider_payment_id,'') = '' then
    raise exception 'Webhook event, Razorpay order and payment IDs are required';
  end if;

  if p_event_type not in ('payment.authorized','payment.failed','payment.captured') then
    return jsonb_build_object('ignored', true);
  end if;

  insert into public.razorpay_payment_webhook_events(
    event_id,event_type,provider_order_id,provider_payment_id,amount_paise,payload
  ) values (
    p_event_id,p_event_type,p_provider_order_id,p_provider_payment_id,p_amount_paise,coalesce(p_payload,'{}'::jsonb)
  ) on conflict(event_id) do nothing;

  get diagnostics v_inserted = row_count;
  if v_inserted = 0 then
    return jsonb_build_object('duplicate', true, 'received', true);
  end if;

  select * into v_tx
  from public.payment_transactions
  where provider = 'razorpay' and provider_order_id = p_provider_order_id
  for update;

  if not found then
    raise exception 'Payment intent not found for Razorpay order %', p_provider_order_id;
  end if;

  if p_currency <> 'INR' or p_amount_paise <> round(v_tx.amount * 100)::bigint then
    raise exception 'Razorpay payment amount or currency does not match the saved Workly order';
  end if;

  if p_event_type = 'payment.captured' then
    if v_tx.status in ('captured','partially_refunded','refunded')
       and v_tx.provider_payment_id is distinct from p_provider_payment_id then
      raise exception 'A different payment is already captured for this Workly order';
    end if;

    update public.payment_transactions
    set provider_payment_id = p_provider_payment_id,
        status = 'captured',
        signature_verified = true,
        webhook_event_id = p_event_id,
        captured_at = coalesce(captured_at, now()),
        updated_at = now()
    where id = v_tx.id;

    update public.orders
    set payment_method = 'razorpay',
        payment_status = 'paid',
        payment_intent_status = 'paid'
    where id = v_tx.order_id;
  elsif p_event_type = 'payment.authorized' then
    if v_tx.status not in ('captured','partially_refunded','refunded') then
      update public.payment_transactions
      set provider_payment_id = p_provider_payment_id,
          status = 'authorized',
          signature_verified = true,
          webhook_event_id = p_event_id,
          updated_at = now()
      where id = v_tx.id;
      update public.orders
      set payment_status = 'checking',
          payment_intent_status = 'authorized'
      where id = v_tx.order_id and payment_status <> 'paid';
    end if;
  elsif p_event_type = 'payment.failed' then
    -- A late failure must never downgrade an authorized or captured payment.
    if v_tx.status not in ('authorized','captured','partially_refunded','refunded') then
      update public.payment_transactions
      set provider_payment_id = p_provider_payment_id,
          status = 'failed',
          signature_verified = true,
          webhook_event_id = p_event_id,
          updated_at = now()
      where id = v_tx.id;
      update public.orders
      set payment_status = 'failed',
          payment_intent_status = 'failed'
      where id = v_tx.order_id and payment_status <> 'paid';
    end if;
  end if;

  return jsonb_build_object('received', true, 'processed', true, 'order_id', v_tx.order_id);
end;
$$;

revoke all on function public.claim_razorpay_payment_intent(uuid,uuid,uuid) from public,anon,authenticated;
revoke all on function public.save_razorpay_payment_intent_result(uuid,uuid,uuid,text,jsonb) from public,anon,authenticated;
revoke all on function public.mark_razorpay_payment_checking(uuid,uuid,uuid) from public,anon,authenticated;
revoke all on function public.apply_razorpay_payment_event(text,text,text,text,bigint,text,jsonb) from public,anon,authenticated;
grant execute on function public.claim_razorpay_payment_intent(uuid,uuid,uuid) to service_role;
grant execute on function public.save_razorpay_payment_intent_result(uuid,uuid,uuid,text,jsonb) to service_role;
grant execute on function public.mark_razorpay_payment_checking(uuid,uuid,uuid) to service_role;
grant execute on function public.apply_razorpay_payment_event(text,text,text,text,bigint,text,jsonb) to service_role;

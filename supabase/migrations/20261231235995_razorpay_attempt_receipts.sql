-- One stable Workly purchase key, one Razorpay receipt/idempotency key per payment attempt.
alter table public.orders
  add column if not exists payment_intent_attempt_number integer not null default 0,
  add column if not exists payment_intent_receipt text;

update public.orders
set payment_intent_attempt_number=1,
    payment_intent_receipt=coalesce(
      nullif(payment_intent_result->>'receipt',''),
      'wm_'||replace(payment_idempotency_key::text,'-','')
    )
where payment_idempotency_key is not null
  and payment_intent_attempt_number=0;

create unique index if not exists orders_payment_intent_receipt_unique
  on public.orders(payment_intent_receipt)
  where payment_intent_receipt is not null;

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
  v_receipt text;
  v_attempt integer;
begin
  if p_order_id is null or p_user_id is null or p_idempotency_key is null then
    return jsonb_build_object('status',422,'error','Order, customer and payment idempotency key are required.');
  end if;

  select * into v_order from public.orders
  where id=p_order_id and customer_id=p_user_id for update;
  if not found then return jsonb_build_object('status',404,'error','Order not found.'); end if;

  if v_order.status='cancelled'
     or lower(coalesce(v_order.payment_status,'')) in ('paid','captured','completed','success','refunded','partially_refunded') then
    return jsonb_build_object('status',409,'error','This order is already paid, cancelled or settled. Do not pay again.');
  end if;

  v_amount_paise:=round(coalesce(v_order.total_amount,v_order.subtotal+coalesce(v_order.delivery_fee,0))*100)::bigint;
  if v_amount_paise<100 then return jsonb_build_object('status',409,'error','The saved order amount is invalid.'); end if;

  if v_order.payment_idempotency_key is not null and v_order.payment_idempotency_key<>p_idempotency_key then
    return jsonb_build_object('status',409,'error','This order already has a payment key. Continue with the existing payment; do not start another one.');
  end if;
  if v_order.payment_intent_amount_paise is not null and v_order.payment_intent_amount_paise<>v_amount_paise then
    return jsonb_build_object('status',409,'error','The order amount changed after payment was started. Contact Workly Mart support; do not pay again.');
  end if;

  if v_order.payment_idempotency_key is null then
    v_attempt:=1;
    v_receipt:='wm_'||replace(p_idempotency_key::text,'-','');
    update public.orders set payment_idempotency_key=p_idempotency_key,
      payment_intent_amount_paise=v_amount_paise,payment_intent_attempt_number=v_attempt,
      payment_intent_receipt=v_receipt,payment_intent_status='creating',
      payment_intent_create_attempted=true
    where id=p_order_id returning * into v_order;
  elsif v_order.payment_intent_status='failed' then
    -- A new provider order is allowed only after the prior provider attempt is confirmed failed.
    v_attempt:=greatest(v_order.payment_intent_attempt_number,1)+1;
    if v_attempt>99 then return jsonb_build_object('status',409,'error','Payment retry limit reached. Contact Workly Mart support.'); end if;
    v_receipt:='wm_'||replace(p_idempotency_key::text,'-','')||'_'||v_attempt::text;
    update public.orders set payment_intent_attempt_number=v_attempt,
      payment_intent_receipt=v_receipt,payment_intent_result=null,
      payment_intent_status='creating',payment_status='pending',
      payment_intent_create_attempted=true
    where id=p_order_id returning * into v_order;
  else
    v_attempt:=greatest(v_order.payment_intent_attempt_number,1);
    v_receipt:=coalesce(v_order.payment_intent_receipt,'wm_'||replace(p_idempotency_key::text,'-',''));
    if v_order.payment_idempotency_key is null then
      return jsonb_build_object('status',500,'error','Payment key reservation failed.');
    end if;
  end if;

  -- Latest attempt only: older failed payment attempts remain immutable audit history.
  select provider_order_id,amount,currency,status
  into v_existing
  from public.payment_transactions
  where order_id=p_order_id and provider='razorpay'
  order by created_at desc limit 1;

  if found and v_existing.status='failed'
     and v_order.payment_intent_status in ('checking','authorized','late_authorization_review') then
    return jsonb_build_object('status',202,'checking',true,
      'error','A payment attempt failed, but the complete provider order is not yet confirmed failed. Do not pay again.');
  end if;

  if found and v_existing.status in ('captured','partially_refunded','refunded') then
    return jsonb_build_object('status',409,'error','A payment is already captured for this order. Order confirmation is being reconciled; do not pay again.');
  end if;
  if found and v_existing.status='authorized' then
    update public.orders set payment_status='checking',payment_intent_status='authorized' where id=p_order_id;
    return jsonb_build_object('status',202,'checking',true,'error','A payment is already authorized. Confirm its status before trying again; do not pay again.');
  end if;
  if found and v_existing.status='created' and v_existing.provider_order_id is not null then
    if round(v_existing.amount*100)::bigint<>v_amount_paise then
      return jsonb_build_object('status',409,'error','Existing Razorpay amount does not match this order. Manual reconciliation required.');
    end if;
    return jsonb_build_object('status',200,'order_id',v_order.id,'amount_paise',v_amount_paise,
      'receipt',v_receipt,'attempt_number',v_attempt,
      'saved_result',coalesce(v_order.payment_intent_result,jsonb_build_object(
        'razorpay_order_id',v_existing.provider_order_id,'amount',v_amount_paise,
        'currency',coalesce(v_existing.currency,'INR'),'receipt',v_receipt)),
      'reused',true,'create_allowed',false);
  end if;

  -- Razorpay documents receipt as a unique idempotency key for POST /v1/orders.
  -- Concurrent/repeated POSTs with this same receipt cannot create a second provider order.
  return jsonb_build_object('status',200,'order_id',v_order.id,'amount_paise',v_amount_paise,
    'receipt',v_receipt,'attempt_number',v_attempt,'reused',false,'create_allowed',true);
end;
$$;

create or replace function public.save_razorpay_payment_intent_result(
  p_order_id uuid,p_user_id uuid,p_idempotency_key uuid,
  p_provider_order_id text,p_result jsonb
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare v_order public.orders%rowtype;
begin
  select * into v_order from public.orders
  where id=p_order_id and customer_id=p_user_id for update;
  if not found or v_order.payment_idempotency_key is distinct from p_idempotency_key then
    raise exception 'Payment intent ownership or idempotency key mismatch';
  end if;
  if v_order.payment_intent_receipt is distinct from p_result->>'receipt'
     and coalesce((p_result->>'legacy_reused')::boolean,false) is not true then
    raise exception 'Payment attempt receipt does not match the current Workly attempt';
  end if;
  if (p_result->>'amount')::bigint is distinct from v_order.payment_intent_amount_paise then
    raise exception 'Payment result amount does not match the saved Workly amount';
  end if;
  if v_order.payment_intent_result is not null
     and coalesce(v_order.payment_intent_result->>'razorpay_order_id','')<>p_provider_order_id then
    raise exception 'A different Razorpay order is already saved for this Workly attempt';
  end if;
  update public.orders set payment_intent_result=p_result,
    payment_intent_receipt=case when coalesce((p_result->>'legacy_reused')::boolean,false)
      then p_result->>'receipt' else payment_intent_receipt end,
    payment_intent_status='created',
    payment_status=case when payment_status='checking' then 'pending' else payment_status end
  where id=p_order_id;
  return jsonb_build_object('saved',true);
end;
$$;

-- Conservative single-shot provider order creation.
-- Razorpay Orders API does not document a general create-order idempotency header.
-- A payment UUID/receipt alone is not a provider-enforced uniqueness constraint.
alter table public.orders
  add column if not exists payment_intent_create_attempted boolean not null default false;

-- Treat all historical in-flight or completed intents as already attempted.
update public.orders
set payment_intent_create_attempted = true
where payment_intent_create_attempted = false
  and (
    payment_intent_status in ('creating','checking','created','authorized','paid')
    or payment_intent_result is not null
    or exists (
      select 1 from public.payment_transactions pt
      where pt.order_id = orders.id and pt.provider = 'razorpay'
    )
  );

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
  v_create_allowed boolean := false;
begin
  if p_order_id is null or p_user_id is null or p_idempotency_key is null then
    return jsonb_build_object('status',422,'error','Order, customer and payment idempotency key are required.');
  end if;

  select * into v_order
  from public.orders
  where id=p_order_id and customer_id=p_user_id
  for update;

  if not found then
    return jsonb_build_object('status',404,'error','Order not found.');
  end if;

  if v_order.status='cancelled'
     or lower(coalesce(v_order.payment_status,'')) in ('paid','captured','completed','success','refunded','partially_refunded') then
    return jsonb_build_object('status',409,'error','This order is already paid, cancelled or settled. Do not pay again.');
  end if;

  v_amount_paise := round(coalesce(v_order.total_amount,v_order.subtotal+coalesce(v_order.delivery_fee,0))*100)::bigint;
  if v_amount_paise<100 then
    return jsonb_build_object('status',409,'error','The saved order amount is invalid.');
  end if;

  if v_order.payment_idempotency_key is not null
     and v_order.payment_idempotency_key<>p_idempotency_key then
    return jsonb_build_object('status',409,'error','This order already has a payment key. Continue with the existing payment; do not start another one.');
  end if;

  if v_order.payment_intent_amount_paise is not null
     and v_order.payment_intent_amount_paise<>v_amount_paise then
    return jsonb_build_object('status',409,'error','The order amount changed after payment was started. Contact Workly Mart support; do not pay again.');
  end if;

  if v_order.payment_idempotency_key is null then
    update public.orders
    set payment_idempotency_key=p_idempotency_key,
        payment_intent_amount_paise=v_amount_paise,
        payment_intent_status='creating'
    where id=p_order_id
    returning * into v_order;
  end if;

  select provider_order_id,amount,currency,status
  into v_existing
  from public.payment_transactions
  where order_id=p_order_id and provider='razorpay'
    and status in ('created','authorized','captured','partially_refunded','refunded')
  order by created_at desc limit 1;

  if found and v_existing.status in ('captured','partially_refunded','refunded') then
    return jsonb_build_object('status',409,'error','A payment is already captured for this order. Order confirmation is being reconciled; do not pay again.');
  end if;
  if found and v_existing.status='authorized' then
    update public.orders set payment_status='checking',payment_intent_status='authorized' where id=p_order_id;
    return jsonb_build_object('status',202,'checking',true,'error','A payment is already authorized. Confirm its status before trying again; do not pay again.');
  end if;

  if v_order.payment_intent_result is not null
     and coalesce(v_order.payment_intent_result->>'razorpay_order_id','')<>'' then
    return jsonb_build_object('status',200,'order_id',v_order.id,'amount_paise',v_amount_paise,
      'saved_result',v_order.payment_intent_result,'reused',true,'create_allowed',false);
  end if;

  if found and v_existing.provider_order_id is not null then
    if round(v_existing.amount*100)::bigint<>v_amount_paise then
      return jsonb_build_object('status',409,'error','Existing Razorpay amount does not match this order. Manual reconciliation required.');
    end if;
    update public.orders
    set payment_intent_status='created',
        payment_intent_result=jsonb_build_object('razorpay_order_id',v_existing.provider_order_id,
          'amount',v_amount_paise,'currency',coalesce(v_existing.currency,'INR'),'legacy_reused',true),
        payment_status=case when payment_status='checking' then 'pending' else payment_status end,
        payment_intent_create_attempted=true
    where id=p_order_id returning * into v_order;
    return jsonb_build_object('status',200,'order_id',v_order.id,'amount_paise',v_amount_paise,
      'saved_result',v_order.payment_intent_result,'reused',true,'create_allowed',false);
  end if;

  -- Exactly one request may ever issue POST /v1/orders for this Workly order.
  -- All subsequent retries only look up the same receipt and otherwise remain checking.
  if not coalesce(v_order.payment_intent_create_attempted,false) then
    update public.orders
    set payment_intent_create_attempted=true,payment_intent_status='creating'
    where id=p_order_id;
    v_create_allowed:=true;
  end if;

  return jsonb_build_object('status',200,'order_id',v_order.id,'amount_paise',v_amount_paise,
    'reused',not v_create_allowed,'create_allowed',v_create_allowed);
end;
$$;

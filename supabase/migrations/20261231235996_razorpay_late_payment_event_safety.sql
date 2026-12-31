-- Preserve every Razorpay provider order attempt, including a late second capture,
-- so reconciliation can detect it instead of losing the event to a partial unique index.
drop index if exists public.payment_transactions_one_razorpay_intent_per_order;

create unique index if not exists payment_transactions_razorpay_provider_order_unique
  on public.payment_transactions(provider,provider_order_id)
  where provider='razorpay' and provider_order_id is not null;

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
  v_order public.orders%rowtype;
  v_current_provider_order text;
begin
  if coalesce(p_event_id,'')='' or coalesce(p_provider_order_id,'')='' or coalesce(p_provider_payment_id,'')='' then
    raise exception 'Webhook event, Razorpay order and payment IDs are required';
  end if;
  if p_event_type not in ('payment.authorized','payment.failed','payment.captured') then
    return jsonb_build_object('ignored',true);
  end if;

  insert into public.razorpay_payment_webhook_events(
    event_id,event_type,provider_order_id,provider_payment_id,amount_paise,payload
  ) values (
    p_event_id,p_event_type,p_provider_order_id,p_provider_payment_id,p_amount_paise,coalesce(p_payload,'{}'::jsonb)
  ) on conflict(event_id) do nothing;
  get diagnostics v_inserted=row_count;
  if v_inserted=0 then return jsonb_build_object('duplicate',true,'received',true); end if;

  select * into v_tx from public.payment_transactions
  where provider='razorpay' and provider_order_id=p_provider_order_id for update;
  if not found then raise exception 'Payment intent not found for Razorpay order %',p_provider_order_id; end if;
  if p_currency<>'INR' or p_amount_paise<>round(v_tx.amount*100)::bigint then
    raise exception 'Razorpay payment amount or currency does not match the saved Workly order';
  end if;

  select * into v_order from public.orders where id=v_tx.order_id for update;
  if not found then raise exception 'Workly order for Razorpay payment was not found'; end if;
  v_current_provider_order:=v_order.payment_intent_result->>'razorpay_order_id';

  if p_event_type='payment.captured' then
    if v_tx.status in ('captured','partially_refunded','refunded')
       and v_tx.provider_payment_id is distinct from p_provider_payment_id then
      raise exception 'A different payment is already captured for this Razorpay order';
    end if;
    update public.payment_transactions set provider_payment_id=p_provider_payment_id,
      status='captured',signature_verified=true,webhook_event_id=p_event_id,
      captured_at=coalesce(captured_at,now()),updated_at=now()
    where id=v_tx.id;

    update public.orders set payment_method='razorpay',payment_status='paid',
      payment_intent_status=case
        when v_current_provider_order is null or v_current_provider_order=p_provider_order_id then 'paid'
        else 'late_capture_review'
      end
    where id=v_tx.order_id;

  elsif p_event_type='payment.authorized' then
    if v_tx.status not in ('captured','partially_refunded','refunded') then
      update public.payment_transactions set provider_payment_id=p_provider_payment_id,
        status='authorized',signature_verified=true,webhook_event_id=p_event_id,updated_at=now()
      where id=v_tx.id;
      if v_current_provider_order is null or v_current_provider_order=p_provider_order_id then
        update public.orders set payment_status='checking',payment_intent_status='authorized'
        where id=v_tx.order_id and payment_status<>'paid';
      else
        update public.orders set payment_status='checking',payment_intent_status='late_authorization_review'
        where id=v_tx.order_id and payment_status<>'paid';
      end if;
    end if;

  elsif p_event_type='payment.failed' then
    -- One failed payment attempt does not prove every attempt for this provider order failed.
    -- The payment-status endpoint checks the complete provider payment list before enabling retry.
    if v_tx.status not in ('authorized','captured','partially_refunded','refunded') then
      update public.payment_transactions set provider_payment_id=p_provider_payment_id,
        status='failed',signature_verified=true,webhook_event_id=p_event_id,
        updated_at=now()
      where id=v_tx.id;
      if v_current_provider_order is null or v_current_provider_order=p_provider_order_id then
        update public.orders set payment_status='checking',payment_intent_status='checking'
        where id=v_tx.order_id and payment_status<>'paid';
      end if;
    end if;
  end if;

  return jsonb_build_object('received',true,'processed',true,'order_id',v_tx.order_id);
end;
$$;

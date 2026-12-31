create or replace function public.finalize_razorpay_customer_refund(p_refund_transaction_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_ref public.refund_transactions%rowtype;
  h record;
  v_tx uuid;
  v_return_result jsonb;
begin
  select * into v_ref
  from public.refund_transactions
  where id=p_refund_transaction_id
  for update;

  if not found or v_ref.status<>'processed' then
    raise exception 'Only a processed Razorpay refund can be finalized';
  end if;

  if v_ref.return_request_id is not null
     or v_ref.order_refund_request_id is not null
     or v_ref.cancellation_request_id is not null then
    v_return_result:=public.settle_seller_wallet_return_charges(v_ref.order_id);
  end if;

  for h in
    select *
    from public.seller_wallet_holds
    where order_id=v_ref.order_id
      and status in ('held','refund_requested','released')
    for update
  loop
    if h.status in ('held','refund_requested') then
      -- The outbound delivery charge was already debited from Hold Balance
      -- by hold_seller_wallet_on_carrier_handover(). Do not debit it again here.
      -- Reverse delivery seller share is separately settled above.
      insert into public.seller_wallet_transactions(
        seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key
      )
      select h.seller_id,w.id,h.shipment_id,h.order_id,'debit',h.gross_sale,
        'Product Sale Reversed For Customer Refund','refund:'||h.id::text||':held-sale-reversal'
      from public.seller_wallets w
      where w.seller_id=h.seller_id
      on conflict(reference_key) do nothing
      returning id into v_tx;

      if v_tx is not null then
        update public.seller_wallets
        set hold_balance=hold_balance-h.gross_sale,updated_at=now()
        where seller_id=h.seller_id;
      end if;
    elsif h.status='released' then
      insert into public.seller_wallet_transactions(
        seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key
      )
      select h.seller_id,w.id,h.shipment_id,h.order_id,'debit',h.gross_sale,
        'Released Sale Reversed For Customer Refund','refund:'||h.id::text||':released-sale-reversal'
      from public.seller_wallets w
      where w.seller_id=h.seller_id
      on conflict(reference_key) do nothing
      returning id into v_tx;

      if v_tx is not null then
        update public.seller_wallets
        set balance=balance-h.gross_sale,updated_at=now()
        where seller_id=h.seller_id;
      end if;
    end if;

    update public.seller_wallet_holds
    set status='refunded',updated_at=now()
    where id=h.id;
  end loop;

  if v_ref.order_refund_request_id is not null then
    update public.order_refund_requests
    set status='paid',admin_note='Razorpay refund processed',reviewed_at=now()
    where id=v_ref.order_refund_request_id;
  end if;

  if v_ref.return_request_id is not null then
    update public.return_requests
    set status='refunded',updated_at=now()
    where id=v_ref.return_request_id;
  end if;

  if v_ref.cancellation_request_id is not null then
    update public.orders
    set status='cancelled',payment_status='refunded'
    where id=v_ref.order_id;
  end if;

  return jsonb_build_object(
    'status','finalized',
    'refund_id',v_ref.id,
    'return_charge_settlement',coalesce(v_return_result,'{}'::jsonb)
  );
end;
$function$;

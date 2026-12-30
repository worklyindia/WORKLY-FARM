create or replace function public.finalize_razorpay_customer_refund(p_refund_transaction_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_ref public.refund_transactions%rowtype;
  h record;
  v_reversal numeric(12,2);
begin
  select * into v_ref
  from public.refund_transactions
  where id = p_refund_transaction_id
  for update;

  if not found or v_ref.status <> 'processed' then
    raise exception 'Only a processed Razorpay refund can be finalized';
  end if;

  for h in
    select *
    from public.seller_wallet_holds
    where order_id = v_ref.order_id
      and status in ('held', 'refund_requested', 'released')
    for update
  loop
    if h.status in ('held', 'refund_requested') then
      update public.seller_wallets
      set hold_balance = greatest(0, hold_balance - h.gross_sale),
          updated_at = now()
      where seller_id = h.seller_id;

      if h.delivery_payer = 'seller' and coalesce(h.delivery_charge, 0) > 0 then
        insert into public.seller_wallet_transactions(
          seller_id, wallet_id, shipment_id, order_id, transaction_type,
          amount, description, reference_key
        )
        select h.seller_id, sw.id, h.shipment_id, h.order_id, 'debit',
               h.delivery_charge, 'Delivery Charge For Refunded Order',
               'refund:' || h.id::text || ':delivery-debit'
        from public.seller_wallets sw
        where sw.seller_id = h.seller_id
        on conflict(reference_key) do nothing;

        if found then
          update public.seller_wallets
          set balance = balance - h.delivery_charge, updated_at = now()
          where seller_id = h.seller_id;
        end if;
      end if;
    elsif h.status = 'released' then
      v_reversal := h.gross_sale -
        case when h.delivery_payer = 'seller' then coalesce(h.delivery_charge, 0) else 0 end;

      if v_reversal > 0 then
        insert into public.seller_wallet_transactions(
          seller_id, wallet_id, shipment_id, order_id, transaction_type,
          amount, description, reference_key
        )
        select h.seller_id, sw.id, h.shipment_id, h.order_id, 'debit',
               v_reversal, 'Released Sale Reversed For Customer Refund',
               'refund:' || h.id::text || ':released-sale-reversal'
        from public.seller_wallets sw
        where sw.seller_id = h.seller_id
        on conflict(reference_key) do nothing;

        if found then
          update public.seller_wallets
          set balance = balance - v_reversal, updated_at = now()
          where seller_id = h.seller_id;
        end if;
      end if;
    end if;

    update public.seller_wallet_holds
    set status = 'refunded', updated_at = now()
    where id = h.id;
  end loop;

  if v_ref.order_refund_request_id is not null then
    update public.order_refund_requests
    set status = 'paid',
        admin_note = 'Razorpay refund processed',
        reviewed_at = now()
    where id = v_ref.order_refund_request_id;
  end if;

  if v_ref.return_request_id is not null then
    update public.return_requests
    set status = 'refunded', updated_at = now()
    where id = v_ref.return_request_id;
  end if;

  if v_ref.cancellation_request_id is not null then
    update public.orders
    set status = 'cancelled', payment_status = 'refunded'
    where id = v_ref.order_id;
  end if;

  return jsonb_build_object('status', 'finalized', 'refund_id', v_ref.id);
end;
$function$;

create or replace function public.admin_review_order_refund(
  p_refund_id uuid,
  p_status text,
  p_note text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_admin uuid := auth.uid();
  v_req public.order_refund_requests%rowtype;
  v_order public.orders%rowtype;
  v_wallet public.customer_wallets%rowtype;
  h record;
  v_seller_reversal numeric(12,2);
begin
  if v_admin is null or not exists (
    select 1 from public.profiles where id = v_admin and role = 'admin'
  ) then
    raise exception 'Admin access required';
  end if;
  if p_status not in ('approved','rejected') then
    raise exception 'Unsupported refund decision';
  end if;

  select * into v_req
  from public.order_refund_requests
  where id = p_refund_id
  for update;

  if not found then raise exception 'Refund request not found'; end if;
  if v_req.status <> 'pending' then raise exception 'Refund request was already reviewed'; end if;

  select * into v_order
  from public.orders
  where id=v_req.order_id and customer_id=v_req.customer_id;
  if not found then raise exception 'Refund request does not match its customer order'; end if;
  if v_req.requested_amount > coalesce(v_order.total_amount,v_order.subtotal+coalesce(v_order.delivery_fee,0)) then
    raise exception 'Refund amount exceeds the order total';
  end if;

  if p_status = 'rejected' then
    update public.order_refund_requests
    set status='rejected', admin_note=nullif(btrim(p_note), ''),
        reviewed_by=v_admin, reviewed_at=now()
    where id=p_refund_id;

    update public.seller_wallet_holds
    set status='held', updated_at=now()
    where order_id=v_req.order_id and status='refund_requested';

    return jsonb_build_object('status','rejected');
  end if;

  insert into public.customer_wallets(customer_id)
  values(v_req.customer_id)
  on conflict(customer_id) do nothing;

  select * into v_wallet
  from public.customer_wallets
  where customer_id=v_req.customer_id
  for update;

  insert into public.customer_wallet_transactions(
    wallet_id, customer_id, transaction_type, amount, description, reference_key, order_id
  )
  values(
    v_wallet.id, v_req.customer_id, 'credit', v_req.requested_amount,
    'Order Refund', 'order-refund:'||v_req.id::text, v_req.order_id
  )
  on conflict(reference_key) do nothing;

  if found then
    update public.customer_wallets
    set balance=balance+v_req.requested_amount, updated_at=now()
    where id=v_wallet.id;
  end if;

  for h in
    select *
    from public.seller_wallet_holds
    where order_id=v_req.order_id
      and status in ('held','refund_requested','released')
    for update
  loop
    if h.status in ('held','refund_requested') then
      -- The product sale is still held: reverse the hold, not available balance.
      update public.seller_wallets
      set hold_balance=greatest(0,hold_balance-h.gross_sale), updated_at=now()
      where seller_id=h.seller_id;

      -- Seller-paid delivery is charged once because it was not debited at hold time.
      if h.delivery_payer='seller' and coalesce(h.delivery_charge,0)>0 then
        insert into public.seller_wallet_transactions(
          seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key
        )
        select h.seller_id,sw.id,h.shipment_id,h.order_id,'debit',h.delivery_charge,
               'Delivery Charge For Refunded Order','refund:'||h.id::text||':delivery-debit'
        from public.seller_wallets sw
        where sw.seller_id=h.seller_id
        on conflict(reference_key) do nothing;

        if found then
          update public.seller_wallets
          set balance=balance-h.delivery_charge, updated_at=now()
          where seller_id=h.seller_id;
        end if;
      end if;
    elsif h.status='released' then
      -- The hold was already released. Delivery expense was already booked during release,
      -- so reverse only the net seller proceeds to avoid charging delivery twice.
      v_seller_reversal := h.gross_sale
        - case when h.delivery_payer='seller' then coalesce(h.delivery_charge,0) else 0 end;

      if v_seller_reversal>0 then
        insert into public.seller_wallet_transactions(
          seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key
        )
        select h.seller_id,sw.id,h.shipment_id,h.order_id,'debit',v_seller_reversal,
               'Released Sale Reversed For Customer Refund','refund:'||h.id::text||':released-sale-reversal'
        from public.seller_wallets sw
        where sw.seller_id=h.seller_id
        on conflict(reference_key) do nothing;

        if found then
          update public.seller_wallets
          set balance=balance-v_seller_reversal, updated_at=now()
          where seller_id=h.seller_id;
        end if;
      end if;
    end if;

    update public.seller_wallet_holds
    set status='refunded', updated_at=now()
    where id=h.id;
  end loop;

  update public.order_refund_requests
  set status='paid', admin_note=nullif(btrim(p_note), ''),
      reviewed_by=v_admin, reviewed_at=now()
  where id=p_refund_id;

  return jsonb_build_object(
    'status','paid',
    'customer_wallet_credit',v_req.requested_amount,
    'seller_and_delivery_ledger_separated',true
  );
end;
$function$;

revoke all on function public.admin_review_order_refund(uuid,text,text) from public, anon;
grant execute on function public.admin_review_order_refund(uuid,text,text) to authenticated;

-- Admin Moderation needs read-only visibility into each party's ledger.
-- RLS remains enabled; ordinary customers and sellers keep their existing policies.
drop policy if exists "admins read seller wallet holds" on public.seller_wallet_holds;
create policy "admins read seller wallet holds"
on public.seller_wallet_holds for select to authenticated
using ((select private.is_workly_admin()));

drop policy if exists "admins read seller wallet transactions" on public.seller_wallet_transactions;
create policy "admins read seller wallet transactions"
on public.seller_wallet_transactions for select to authenticated
using ((select private.is_workly_admin()));

drop policy if exists "admins read customer wallet transactions" on public.customer_wallet_transactions;
create policy "admins read customer wallet transactions"
on public.customer_wallet_transactions for select to authenticated
using ((select private.is_workly_admin()));


-- Refund requests must be created only through request_order_refund(), which
-- derives the amount from the order total. Direct table inserts would let a
-- customer submit an inflated requested_amount for admin approval.
drop policy if exists order_refund_requests_customer_insert on public.order_refund_requests;
revoke insert on table public.order_refund_requests from public, anon, authenticated;

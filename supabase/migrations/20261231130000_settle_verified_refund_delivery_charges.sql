-- Refund reverse-delivery seller share is charged only after an actual carrier invoice is verified.
-- Reconcile-after-delivery is also handled: verifying the invoice later triggers settlement.
-- Cancellation refunds with a verified return shipment use the same Shared Cost seller share.

create or replace function public.settle_seller_wallet_return_charges(p_order_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  r record;
  s public.shared_delivery_cost_settings%rowtype;
  h public.seller_wallet_holds%rowtype;
  w public.seller_wallets%rowtype;
  v_seller_share numeric(12,2);
  v_tx uuid;
  v_count integer := 0;
begin
  if coalesce(current_setting('request.jwt.claim.role',true),'') <> 'service_role'
     and current_user not in ('postgres','supabase_admin') then
    raise exception 'Service role required';
  end if;

  select * into s
  from public.shared_delivery_cost_settings
  where id=1 and is_enabled=true;
  if not found then raise exception 'Shared Cost Settings unavailable'; end if;

  for r in
    select rs.*
    from public.shiprocket_return_shipments rs
    where rs.order_id=p_order_id
      and lower(coalesce(rs.current_status,'')) in ('delivered','delivery completed','successfully delivered')
      and rs.charge_source='shiprocket_invoice_verified'
      and nullif(btrim(coalesce(rs.charge_invoice_ref,'')),'') is not null
      and coalesce(rs.reverse_charge,0)>0
    order by rs.created_at
    for update
  loop
    v_seller_share := round(round(r.reverse_charge,2) * s.seller_percent / 100,2);
    if v_seller_share <= 0 then continue; end if;

    insert into public.seller_wallets(seller_id)
    values(r.seller_id) on conflict(seller_id) do nothing;

    select * into w
    from public.seller_wallets
    where seller_id=r.seller_id
    for update;

    select * into h
    from public.seller_wallet_holds
    where shipment_id=(
      select sh.id
      from public.shiprocket_shipments sh
      where sh.order_id=r.order_id and sh.seller_id=r.seller_id
      order by sh.created_at desc limit 1
    )
    order by created_at desc
    limit 1
    for update;

    insert into public.seller_wallet_transactions(
      seller_id,wallet_id,shipment_id,order_id,return_shipment_id,
      transaction_type,amount,description,reference_key
    )
    values(
      r.seller_id,w.id,h.shipment_id,r.order_id,r.id,
      'debit',v_seller_share,'Seller Share Of Verified Refund Delivery Charge',
      'return:'||r.id::text||':reverse-delivery-debit'
    )
    on conflict(reference_key) do nothing
    returning id into v_tx;

    if v_tx is not null then
      update public.seller_wallets
      set hold_balance=hold_balance-v_seller_share, updated_at=now()
      where id=w.id;

      if h.id is not null then
        update public.seller_wallet_holds
        set hold_debits=coalesce(hold_debits,0)+v_seller_share, updated_at=now()
        where id=h.id;
      end if;

      v_count := v_count+1;
    end if;
  end loop;

  return jsonb_build_object(
    'settled_shipments',v_count,
    'seller_share_percent',s.seller_percent,
    'currency','INR',
    'debit_from','hold_balance',
    'requires_verified_carrier_invoice',true,
    'allow_negative_hold_balance',true
  );
end;
$function$;

create or replace function public.finalize_razorpay_customer_refund(p_refund_transaction_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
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

create or replace function public.settle_verified_return_charge_after_invoice()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if new.charge_source='shiprocket_invoice_verified'
     and nullif(btrim(coalesce(new.charge_invoice_ref,'')),'') is not null
     and lower(coalesce(new.current_status,'')) in ('delivered','delivery completed','successfully delivered') then
    perform public.settle_seller_wallet_return_charges(new.order_id);
  end if;
  return new;
end;
$function$;

drop trigger if exists settle_verified_return_charge_after_invoice
on public.shiprocket_return_shipments;

create trigger settle_verified_return_charge_after_invoice
after insert or update of reverse_charge,charge_source,charge_invoice_ref,current_status
on public.shiprocket_return_shipments
for each row
execute function public.settle_verified_return_charge_after_invoice();

revoke all on function public.settle_seller_wallet_return_charges(uuid) from public,anon,authenticated;
grant execute on function public.settle_seller_wallet_return_charges(uuid) to service_role;
revoke all on function public.finalize_razorpay_customer_refund(uuid) from public,anon,authenticated;
grant execute on function public.finalize_razorpay_customer_refund(uuid) to service_role;

revoke all on function public.settle_verified_return_charge_after_invoice() from public,anon,authenticated;
grant execute on function public.settle_verified_return_charge_after_invoice() to service_role;

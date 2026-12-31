-- Debit the seller's configured share of reverse pickup at courier handover.
-- Reconcile the booking estimate against the verified final invoice exactly once.
CREATE OR REPLACE FUNCTION public.settle_seller_wallet_return_charges(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
declare
  r record;
  s public.shared_delivery_cost_settings%rowtype;
  h public.seller_wallet_holds%rowtype;
  w public.seller_wallets%rowtype;
  v_seller_share numeric(12,2);
  v_estimated_share numeric(12,2);
  v_delta numeric(12,2);
  v_tx uuid;
  v_count integer := 0;
  v_estimate_tx uuid;
begin
  if coalesce(current_setting('request.jwt.claim.role',true),'') <> 'service_role'
     and current_user not in ('postgres','supabase_admin') then
    raise exception 'Service role required';
  end if;

  select * into s from public.shared_delivery_cost_settings where id=1 and is_enabled=true;
  if not found then raise exception 'Shared Cost Settings unavailable'; end if;

  for r in
    select rs.*
    from public.shiprocket_return_shipments rs
    where rs.order_id=p_order_id
      and coalesce(rs.reverse_charge,0)>0
      and (
        (
          rs.charge_source='shiprocket_serviceability_booking_quote'
          and (
            lower(coalesce(rs.current_status,'')) like '%picked up%'
            or lower(coalesce(rs.current_status,'')) like '%pickup completed%'
            or lower(coalesce(rs.current_status,'')) like '%in transit%'
            or lower(coalesce(rs.current_status,'')) like '%received by courier%'
            or lower(coalesce(rs.current_status,'')) like '%shipment collected%'
            or lower(coalesce(rs.current_status,'')) like '%reached origin%'
            or lower(coalesce(rs.current_status,'')) in ('delivered','delivery completed','successfully delivered')
          )
        )
        or (
          rs.charge_source='shiprocket_invoice_verified'
          and nullif(btrim(coalesce(rs.charge_invoice_ref,'')),'') is not null
          and lower(coalesce(rs.current_status,'')) in ('delivered','delivery completed','successfully delivered')
        )
      )
    order by rs.created_at
    for update
  loop
    v_seller_share := round(round(r.reverse_charge,2) * s.seller_percent / 100,2);
    if v_seller_share <= 0 then continue; end if;

    insert into public.seller_wallets(seller_id)
    values(r.seller_id) on conflict(seller_id) do nothing;

    select * into w from public.seller_wallets where seller_id=r.seller_id for update;

    select * into h
    from public.seller_wallet_holds
    where shipment_id=(
      select sh.id from public.shiprocket_shipments sh
      where sh.order_id=r.order_id and sh.seller_id=r.seller_id
      order by sh.created_at desc limit 1
    )
    order by created_at desc limit 1 for update;

    if r.charge_source='shiprocket_serviceability_booking_quote' then
      v_tx:=null;
      insert into public.seller_wallet_transactions(
        seller_id,wallet_id,shipment_id,order_id,return_shipment_id,
        transaction_type,amount,description,reference_key
      )
      values(
        r.seller_id,w.id,h.shipment_id,r.order_id,r.id,
        'debit',v_seller_share,'Estimated Seller Share Of Reverse Delivery Charge',
        'return:'||r.id::text||':reverse-delivery-estimate-debit'
      )
      on conflict(reference_key) do nothing returning id into v_tx;

      if v_tx is not null then
        update public.seller_wallets set hold_balance=hold_balance-v_seller_share,updated_at=now() where id=w.id;
        if h.id is not null then
          update public.seller_wallet_holds set hold_debits=coalesce(hold_debits,0)+v_seller_share,updated_at=now() where id=h.id;
        end if;
        v_count:=v_count+1;
      end if;
    else
      select id,amount into v_estimate_tx,v_estimated_share
      from public.seller_wallet_transactions
      where reference_key='return:'||r.id::text||':reverse-delivery-estimate-debit';

      if v_estimate_tx is not null then
        v_delta:=round(v_seller_share-coalesce(v_estimated_share,0),2);
        if v_delta>0 then
          v_tx:=null;
          insert into public.seller_wallet_transactions(
            seller_id,wallet_id,shipment_id,order_id,return_shipment_id,
            transaction_type,amount,description,reference_key
          )
          values(r.seller_id,w.id,h.shipment_id,r.order_id,r.id,'debit',v_delta,
            'Final Reverse Delivery Invoice Adjustment',
            'return:'||r.id::text||':reverse-delivery-invoice-adjustment')
          on conflict(reference_key) do nothing returning id into v_tx;
          if v_tx is not null then
            update public.seller_wallets set hold_balance=hold_balance-v_delta,updated_at=now() where id=w.id;
            if h.id is not null then
              update public.seller_wallet_holds set hold_debits=coalesce(hold_debits,0)+v_delta,updated_at=now() where id=h.id;
            end if;
            v_count:=v_count+1;
          end if;
        elsif v_delta<0 then
          v_tx:=null;
          insert into public.seller_wallet_transactions(
            seller_id,wallet_id,shipment_id,order_id,return_shipment_id,
            transaction_type,amount,description,reference_key
          )
          values(r.seller_id,w.id,h.shipment_id,r.order_id,r.id,'credit',abs(v_delta),
            'Reverse Delivery Invoice Credit Adjustment',
            'return:'||r.id::text||':reverse-delivery-invoice-adjustment')
          on conflict(reference_key) do nothing returning id into v_tx;
          if v_tx is not null then
            update public.seller_wallets set hold_balance=hold_balance+abs(v_delta),updated_at=now() where id=w.id;
            if h.id is not null then
              update public.seller_wallet_holds set hold_debits=greatest(0,coalesce(hold_debits,0)-abs(v_delta)),updated_at=now() where id=h.id;
            end if;
            v_count:=v_count+1;
          end if;
        end if;
      else
        v_tx:=null;
        insert into public.seller_wallet_transactions(
          seller_id,wallet_id,shipment_id,order_id,return_shipment_id,
          transaction_type,amount,description,reference_key
        )
        values(r.seller_id,w.id,h.shipment_id,r.order_id,r.id,'debit',v_seller_share,
          'Seller Share Of Verified Reverse Delivery Charge',
          'return:'||r.id::text||':reverse-delivery-debit')
        on conflict(reference_key) do nothing returning id into v_tx;
        if v_tx is not null then
          update public.seller_wallets set hold_balance=hold_balance-v_seller_share,updated_at=now() where id=w.id;
          if h.id is not null then
            update public.seller_wallet_holds set hold_debits=coalesce(hold_debits,0)+v_seller_share,updated_at=now() where id=h.id;
          end if;
          v_count:=v_count+1;
        end if;
      end if;
    end if;
  end loop;

  return jsonb_build_object(
    'settled_shipments',v_count,
    'seller_share_percent',s.seller_percent,
    'currency','INR',
    'debit_from','hold_balance',
    'booking_quote_debited_at_carrier_handover',true,
    'verified_invoice_reconciled_once',true,
    'allow_negative_hold_balance',true
  );
end;
$function$;

REVOKE ALL ON FUNCTION public.settle_seller_wallet_return_charges(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.settle_seller_wallet_return_charges(uuid) TO service_role;

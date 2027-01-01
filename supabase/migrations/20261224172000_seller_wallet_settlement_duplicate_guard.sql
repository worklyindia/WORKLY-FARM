create or replace function public.settle_seller_wallet_for_shipment(p_shipment_id uuid, p_delivery_charge numeric)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_shipment public.shiprocket_shipments%rowtype;
  v_wallet public.seller_wallets%rowtype;
  v_sale numeric(12,2);
  v_charge numeric(12,2);
  v_credit_key text;
  v_debit_key text;
  v_credit_inserted boolean := false;
  v_debit_inserted boolean := false;
begin
  if coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role' then raise exception 'Service role required'; end if;
  select * into v_shipment from public.shiprocket_shipments where id=p_shipment_id for update;
  if not found then raise exception 'Shipment not found'; end if;
  if lower(coalesce(v_shipment.current_status,'')) not in ('delivered','delivery completed','successfully delivered') then raise exception 'Shipment is not delivered'; end if;
  if v_shipment.seller_id is null then raise exception 'Shipment seller is missing'; end if;
  if v_shipment.settlement_status='settled' then
    return jsonb_build_object('settled',true,'duplicate',true,'delivery_charge',v_shipment.delivery_charge);
  end if;
  -- Only an explicitly supplied, verified amount is billable; ignore legacy/estimated values.
  v_charge := p_delivery_charge;
  if v_charge is not null and (v_charge < 0 or v_charge >= 1000000000) then raise exception 'Invalid actual delivery charge'; end if;
  select coalesce(sum(oi.quantity*oi.unit_price),0)::numeric(12,2) into v_sale
    from public.order_items oi where oi.order_id=v_shipment.order_id and oi.seller_id=v_shipment.seller_id;
  if v_sale <= 0 then raise exception 'No seller order item amount found'; end if;
  insert into public.seller_wallets(seller_id) values(v_shipment.seller_id) on conflict(seller_id) do nothing;
  select * into v_wallet from public.seller_wallets where seller_id=v_shipment.seller_id for update;
  v_credit_key := 'shipment:'||p_shipment_id::text||':sale-credit';
  v_debit_key := 'shipment:'||p_shipment_id::text||':shiprocket-debit';
  insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
    values(v_shipment.seller_id,v_wallet.id,p_shipment_id,v_shipment.order_id,'credit',v_sale,'Delivered product sale credit',v_credit_key)
    on conflict(reference_key) do nothing;
  v_credit_inserted := found;
  if v_charge is not null and v_charge > 0 then
    insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
      values(v_shipment.seller_id,v_wallet.id,p_shipment_id,v_shipment.order_id,'debit',v_charge,'Verified Shiprocket delivery charge',v_debit_key)
      on conflict(reference_key) do nothing;
    v_debit_inserted := found;
  end if;
  update public.seller_wallets set balance=balance+(case when v_credit_inserted then v_sale else 0 end)-(case when v_debit_inserted then v_charge else 0 end),updated_at=now() where id=v_wallet.id;
  update public.shiprocket_shipments set delivery_charge=v_charge,
    settlement_status=case when v_charge is null then 'pending_charge' else 'settled' end,
    delivered_at=coalesce(delivered_at,now()),
    settlement_error=case when v_charge is null then 'Sale credited; waiting for verified final Shiprocket charge' else null end,
    updated_at=now() where id=p_shipment_id;
  return jsonb_build_object('settled',v_charge is not null,'sale_credited',true,'sale_credit',v_sale,
    'delivery_charge',v_charge,'reason',case when v_charge is null then 'actual_charge_pending' else 'settled' end);
end;
$$;
revoke all on function public.settle_seller_wallet_for_shipment(uuid,numeric) from public,anon,authenticated;
grant execute on function public.settle_seller_wallet_for_shipment(uuid,numeric) to service_role;
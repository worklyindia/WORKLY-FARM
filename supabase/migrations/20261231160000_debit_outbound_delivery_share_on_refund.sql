-- On a delivered-order refund, debit the seller's already allocated outbound delivery share
-- from Hold Balance before reversing the product sale. Released holds already had this charge
-- deducted during normal release and must not be charged twice.
do $migration$
declare v_definition text;
declare v_needle text;
declare v_insert text;
begin
  v_definition := pg_get_functiondef('public.finalize_razorpay_customer_refund(uuid)'::regprocedure);
  v_needle := '    if h.status in (''held'',''refund_requested'') then' || chr(10);
  v_insert := v_needle ||
    '      if coalesce(h.delivery_charge,0)>0 then' || chr(10) ||
    '        insert into public.seller_wallet_transactions(' || chr(10) ||
    '          seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key' || chr(10) ||
    '        )' || chr(10) ||
    '        select h.seller_id,w.id,h.shipment_id,h.order_id,''debit'',h.delivery_charge,' ||
    '''Outbound Delivery Charge On Refunded Order'',''refund:''||h.id::text||'':outbound-delivery-debit''' || chr(10) ||
    '        from public.seller_wallets w where w.seller_id=h.seller_id' || chr(10) ||
    '        on conflict(reference_key) do nothing returning id into v_tx;' || chr(10) ||
    '        if v_tx is not null then' || chr(10) ||
    '          update public.seller_wallets set hold_balance=hold_balance-h.delivery_charge,updated_at=now() where seller_id=h.seller_id;' || chr(10) ||
    '          update public.seller_wallet_holds set hold_debits=coalesce(hold_debits,0)+h.delivery_charge,updated_at=now() where id=h.id;' || chr(10) ||
    '        end if;' || chr(10) ||
    '      end if;' || chr(10);
  if position(v_insert in v_definition)=0 then
    if position(v_needle in v_definition)=0 then
      raise exception 'Expected refund finalization block not found; refusing unsafe edit';
    end if;
    v_definition:=replace(v_definition,v_needle,v_insert);
    execute v_definition;
  end if;
end;
$migration$;

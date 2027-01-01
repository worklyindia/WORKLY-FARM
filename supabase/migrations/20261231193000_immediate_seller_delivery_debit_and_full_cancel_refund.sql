-- Make the seller delivery share visible as an immediate Hold Balance debit at courier handover.
-- Reuse the same idempotency key in refund/release paths so it can never be charged twice.

do $patch_hold$
declare definition text;
  old_decl text := 'v_wallet public.seller_wallets%rowtype; v_hold public.seller_wallet_holds%rowtype; v_inserted uuid;';
  new_decl text := 'v_wallet public.seller_wallets%rowtype; v_hold public.seller_wallet_holds%rowtype; v_inserted uuid; v_debit uuid;';
  old_body text := 'if v_inserted is not null then update public.seller_wallets set hold_balance=hold_balance+v_sale,updated_at=now() where id=v_wallet.id; end if;';
  new_body text := 'if v_inserted is not null then
    update public.seller_wallets set hold_balance=hold_balance+v_sale,updated_at=now() where id=v_wallet.id;
    if coalesce(v_seller_charge,0)>0 then
      insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
      values(sh.seller_id,v_wallet.id,p_shipment_id,sh.order_id,''debit'',v_seller_charge,''Outbound Delivery Charge At Carrier Handover'',''hold:''||v_inserted::text||'':delivery-debit'')
      on conflict(reference_key) do nothing returning id into v_debit;
      if v_debit is not null then
        update public.seller_wallets set hold_balance=hold_balance-v_seller_charge,updated_at=now() where id=v_wallet.id;
        update public.seller_wallet_holds set hold_debits=coalesce(hold_debits,0)+v_seller_charge,updated_at=now() where id=v_inserted;
      end if;
    end if;
  end if;';
begin
 select pg_get_functiondef('public.hold_seller_wallet_on_carrier_handover(uuid)'::regprocedure) into definition;
 if position(old_decl in definition)=0 then
   if position('v_debit uuid;' in definition)=0 then raise exception 'Hold function declaration patch point not found'; end if;
 else definition:=replace(definition,old_decl,new_decl); end if;
 if position(old_body in definition)=0 then
   if position('Outbound Delivery Charge At Carrier Handover' in definition)=0 then raise exception 'Hold function body patch point not found'; end if;
 else definition:=replace(definition,old_body,new_body); end if;
 execute definition;
end;
$patch_hold$;

-- Invoice changes adjust the live Hold Balance until release; after release they adjust Available Balance.
do $patch_settle$
declare definition text;
  old_condition text := 'if v_hold.status in (''released'',''refunded'') and v_hold.delivery_payer=''seller'' then';
  new_condition text := 'if v_hold.status in (''in_transit'',''held'',''released'',''refunded'') and v_hold.delivery_payer=''seller'' then';
  old_debit text := 'if found then if v_hold.status=''refunded'' then update public.seller_wallets set hold_balance=hold_balance-v_delta,updated_at=now() where id=v_wallet.id; else update public.seller_wallets set balance=balance-v_delta,updated_at=now() where id=v_wallet.id; end if; end if;';
  new_debit text := 'if found then
            if v_hold.status in (''in_transit'',''held'',''refunded'') then
              update public.seller_wallets set hold_balance=hold_balance-v_delta,updated_at=now() where id=v_wallet.id;
              update public.seller_wallet_holds set hold_debits=coalesce(hold_debits,0)+v_delta,updated_at=now() where id=v_hold.id;
            else update public.seller_wallets set balance=balance-v_delta,updated_at=now() where id=v_wallet.id; end if;
          end if;';
  old_credit text := 'if found then if v_hold.status=''refunded'' then update public.seller_wallets set hold_balance=hold_balance+abs(v_delta),updated_at=now() where id=v_wallet.id; else update public.seller_wallets set balance=balance+abs(v_delta),updated_at=now() where id=v_wallet.id; end if; end if;';
  new_credit text := 'if found then
            if v_hold.status in (''in_transit'',''held'',''refunded'') then
              update public.seller_wallets set hold_balance=hold_balance+abs(v_delta),updated_at=now() where id=v_wallet.id;
              update public.seller_wallet_holds set hold_debits=greatest(0,coalesce(hold_debits,0)-abs(v_delta)),updated_at=now() where id=v_hold.id;
            else update public.seller_wallets set balance=balance+abs(v_delta),updated_at=now() where id=v_wallet.id; end if;
          end if;';
begin
 select pg_get_functiondef('public.settle_seller_wallet_for_shipment(uuid,numeric)'::regprocedure) into definition;
 if position(old_condition in definition)=0 then
   if position(new_condition in definition)=0 then raise exception 'Settlement condition patch point not found'; end if;
 else definition:=replace(definition,old_condition,new_condition); end if;
 if position(old_debit in definition)>0 then definition:=replace(definition,old_debit,new_debit); end if;
 if position(old_credit in definition)>0 then definition:=replace(definition,old_credit,new_credit); end if;
 execute definition;
end;
$patch_settle$;

-- Final release must not subtract delivery twice. It also backfills the delivery debit for legacy holds.
create or replace function public.release_expired_seller_wallet_holds()
returns integer
language plpgsql
security definer
set search_path=''
as $function$
declare
 h record;
 w public.seller_wallets%rowtype;
 v_remaining_hold numeric(12,2);
 v_recovery numeric(12,2);
 v_credit numeric(12,2);
 v_tx uuid;
 v_count integer:=0;
begin
 for h in
   select * from public.seller_wallet_holds
   where status='held' and release_at<=now() and delivery_charge is not null
   order by release_at for update skip locked
 loop
   insert into public.seller_wallets(seller_id) values(h.seller_id) on conflict(seller_id) do nothing;
   select * into w from public.seller_wallets where seller_id=h.seller_id for update;

   -- Legacy holds may not yet have an outbound delivery debit.
   if h.delivery_payer='seller' and coalesce(h.delivery_charge,0)>0 then
     insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
     values(h.seller_id,w.id,h.shipment_id,h.order_id,'debit',h.delivery_charge,'Outbound Delivery Charge','hold:'||h.id::text||':delivery-debit')
     on conflict(reference_key) do nothing returning id into v_tx;
     if v_tx is not null then
       update public.seller_wallets set hold_balance=hold_balance-h.delivery_charge,updated_at=now() where id=w.id;
       update public.seller_wallet_holds set hold_debits=coalesce(hold_debits,0)+h.delivery_charge,updated_at=now() where id=h.id;
       h.hold_debits:=coalesce(h.hold_debits,0)+h.delivery_charge;
     end if;
   end if;

   v_remaining_hold:=greatest(0,h.gross_sale-coalesce(h.hold_debits,0));
   v_recovery:=least(v_remaining_hold,greatest(0,v_remaining_hold-w.hold_balance));
   v_credit:=v_remaining_hold-v_recovery;

   if v_recovery>0 then
     insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
     values(h.seller_id,w.id,h.shipment_id,h.order_id,'debit',v_recovery,'Recovery Of Previous Negative Hold Balance','hold:'||h.id::text||':negative-balance-recovery')
     on conflict(reference_key) do nothing;
   end if;
   if v_credit>0 then
     insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
     values(h.seller_id,w.id,h.shipment_id,h.order_id,'credit',v_credit,'Released Product Sale','hold:'||h.id::text||':sale-release')
     on conflict(reference_key) do nothing;
   end if;

   update public.seller_wallets
   set balance=balance+v_credit,hold_balance=hold_balance-v_remaining_hold+v_recovery,updated_at=now()
   where id=w.id;
   update public.seller_wallet_holds set status='released',updated_at=now() where id=h.id and status='held';
   update public.shiprocket_shipments
   set settlement_status=case when delivery_charge_source in ('checkout_quote_estimate','booking_rate_estimate') then 'pending_charge' else 'settled' end,
       updated_at=now()
   where id=h.shipment_id;
   v_count:=v_count+1;
 end loop;
 return v_count;
end;
$function$;

-- Use the same outbound-debit key in refund finalization; a handover debit is therefore not repeated.
do $patch_refund$
declare definition text;
 old_key text := '''refund:''||h.id::text||'':outbound-delivery-debit''';
 new_key text := '''hold:''||h.id::text||'':delivery-debit''';
begin
 select pg_get_functiondef('public.finalize_razorpay_customer_refund(uuid)'::regprocedure) into definition;
 if position(old_key in definition)=0 then
   if position(new_key in definition)=0 then raise exception 'Refund outbound debit key patch point not found'; end if;
 else definition:=replace(definition,old_key,new_key); end if;
 execute definition;
end;
$patch_refund$;

revoke all on function public.release_expired_seller_wallet_holds() from public,anon,authenticated;
grant execute on function public.release_expired_seller_wallet_holds() to service_role;

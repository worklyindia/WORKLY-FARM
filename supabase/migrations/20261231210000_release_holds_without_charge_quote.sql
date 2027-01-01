-- Ensure delivered seller holds are released after 24 hours even when the carrier charge is not yet available.
-- A later verified carrier invoice is reconciled against Available Balance by settle_seller_wallet_for_shipment.
CREATE OR REPLACE FUNCTION public.release_expired_seller_wallet_holds()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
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
   where status='held' and release_at<=now()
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

REVOKE ALL ON FUNCTION public.release_expired_seller_wallet_holds() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.release_expired_seller_wallet_holds() TO service_role;

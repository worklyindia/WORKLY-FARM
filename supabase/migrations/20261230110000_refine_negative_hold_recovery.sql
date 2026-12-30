-- Refine negative hold recovery when some seller charges were already debited from the hold.
create or replace function public.release_expired_seller_wallet_holds()
returns integer language plpgsql security definer set search_path='' as $$
declare h record; w public.seller_wallets%rowtype; v_net numeric(12,2); v_recovery numeric(12,2); v_credit numeric(12,2); v_remaining_hold numeric(12,2); v_count integer:=0;
begin
 for h in select * from public.seller_wallet_holds where status='held' and release_at<=now() and delivery_charge is not null order by release_at for update skip locked
 loop
  insert into public.seller_wallets(seller_id) values(h.seller_id) on conflict(seller_id) do nothing;
  select * into w from public.seller_wallets where seller_id=h.seller_id for update;
  v_remaining_hold:=greatest(0,h.gross_sale-coalesce(h.hold_debits,0));
  v_net:=greatest(0,v_remaining_hold-case when h.delivery_payer='seller' then coalesce(h.delivery_charge,0) else 0 end);
  v_recovery:=least(v_net,greatest(0,v_remaining_hold-w.hold_balance)); v_credit:=v_net-v_recovery;
  if h.delivery_payer='seller' and coalesce(h.delivery_charge,0)>0 then
   insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
   values(h.seller_id,w.id,h.shipment_id,h.order_id,'debit',h.delivery_charge,'Delivery Charge','hold:'||h.id::text||':delivery-debit') on conflict(reference_key) do nothing;
  end if;
  if v_recovery>0 then
   insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
   values(h.seller_id,w.id,h.shipment_id,h.order_id,'debit',v_recovery,'Recovery Of Previous Negative Hold Balance','hold:'||h.id::text||':negative-balance-recovery') on conflict(reference_key) do nothing;
  end if;
  if v_credit>0 then
   insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
   values(h.seller_id,w.id,h.shipment_id,h.order_id,'credit',v_credit,'Released Product Sale','hold:'||h.id::text||':sale-release') on conflict(reference_key) do nothing;
  end if;
  update public.seller_wallets set balance=balance+v_credit,hold_balance=hold_balance-v_remaining_hold+v_recovery,updated_at=now() where id=w.id;
  update public.seller_wallet_holds set status='released',updated_at=now() where id=h.id and status='held';
  update public.shiprocket_shipments set settlement_status=case when delivery_charge_source in ('checkout_quote_estimate','booking_rate_estimate') then 'pending_charge' else 'settled' end,updated_at=now() where id=h.shipment_id;
  v_count:=v_count+1;
 end loop; return v_count;
end; $$;
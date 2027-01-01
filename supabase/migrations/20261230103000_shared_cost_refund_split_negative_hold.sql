-- Refund delivery charges use the saved Shared Cost percentages.
-- Seller share is charged from hold balance; customer share is deducted from refund.
-- Product sale reversal may make hold balance negative. Future releases recover that debt.

create or replace function public.apply_seller_wallet_hold_debit(p_hold_id uuid,p_amount numeric,p_description text,p_reference_key text,p_return_shipment_id uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare h public.seller_wallet_holds%rowtype; w public.seller_wallets%rowtype; v_amount numeric(12,2); v_tx uuid;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'') <> 'service_role' and current_user not in ('postgres','supabase_admin') then raise exception 'Service role required'; end if;
 v_amount:=round(p_amount,2); if v_amount is null or v_amount<=0 then raise exception 'Wallet debit must be greater than zero'; end if;
 if nullif(btrim(coalesce(p_reference_key,'')),'') is null then raise exception 'Wallet reference key is required'; end if;
 select * into h from public.seller_wallet_holds where id=p_hold_id for update; if not found then raise exception 'Seller wallet hold not found'; end if;
 insert into public.seller_wallets(seller_id) values(h.seller_id) on conflict(seller_id) do nothing;
 select * into w from public.seller_wallets where seller_id=h.seller_id for update;
 insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,return_shipment_id,transaction_type,amount,description,reference_key)
 values(h.seller_id,w.id,h.shipment_id,h.order_id,p_return_shipment_id,'debit',v_amount,btrim(p_description),btrim(p_reference_key))
 on conflict(reference_key) do nothing returning id into v_tx;
 if v_tx is null then return jsonb_build_object('duplicate',true,'debited',false,'amount',v_amount); end if;
 update public.seller_wallets set hold_balance=hold_balance-v_amount,updated_at=now() where id=w.id;
 update public.seller_wallet_holds set hold_debits=coalesce(hold_debits,0)+v_amount,updated_at=now() where id=h.id;
 return jsonb_build_object('duplicate',false,'debited',true,'amount',v_amount,'from_hold',v_amount,'from_available',0);
end; $$;

create or replace function public.settle_seller_wallet_return_charges(p_order_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare r record; s public.shared_delivery_cost_settings%rowtype; v_result jsonb; v_seller_share numeric(12,2); v_count integer:=0;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'') <> 'service_role' and current_user not in ('postgres','supabase_admin') then raise exception 'Service role required'; end if;
 select * into s from public.shared_delivery_cost_settings where id=1 and is_enabled=true;
 if not found then raise exception 'Shared Cost Settings unavailable'; end if;
 for r in select rs.*,h.id wallet_hold_id from public.shiprocket_return_shipments rs
 left join public.seller_wallet_holds h on h.shipment_id=(select sh.id from public.shiprocket_shipments sh where sh.order_id=rs.order_id and sh.seller_id=rs.seller_id order by sh.created_at desc limit 1)
 where rs.order_id=p_order_id and lower(coalesce(rs.current_status,'')) in ('delivered','delivery completed','successfully delivered') and coalesce(rs.reverse_charge,0)>0 for update of rs
 loop
  v_seller_share:=round(round(r.reverse_charge,2)*s.seller_percent/100,2);
  if r.wallet_hold_id is not null then
   v_result:=public.apply_seller_wallet_hold_debit(r.wallet_hold_id,v_seller_share,'Seller Share Of Verified Refund Delivery Charge','return:'||r.id::text||':reverse-delivery-debit',r.id);
   if coalesce((v_result->>'debited')::boolean,false) then v_count:=v_count+1; end if;
  else
   insert into public.seller_wallets(seller_id) values(r.seller_id) on conflict(seller_id) do nothing;
   insert into public.seller_wallet_transactions(seller_id,wallet_id,order_id,return_shipment_id,transaction_type,amount,description,reference_key)
   select r.seller_id,w.id,r.order_id,r.id,'debit',v_seller_share,'Seller Share Of Verified Refund Delivery Charge','return:'||r.id::text||':reverse-delivery-debit'
   from public.seller_wallets w where w.seller_id=r.seller_id on conflict(reference_key) do nothing;
   if found then update public.seller_wallets set balance=balance-v_seller_share,updated_at=now() where seller_id=r.seller_id; v_count:=v_count+1; end if;
  end if;
 end loop;
 return jsonb_build_object('settled_shipments',v_count,'seller_share_percent',s.seller_percent,'currency','INR');
end; $$;

create or replace function public.finalize_razorpay_customer_refund(p_refund_transaction_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_ref public.refund_transactions%rowtype; h record; v_tx uuid; v_return_result jsonb;
begin
 select * into v_ref from public.refund_transactions where id=p_refund_transaction_id for update;
 if not found or v_ref.status<>'processed' then raise exception 'Only a processed Razorpay refund can be finalized'; end if;
 if v_ref.return_request_id is not null or v_ref.order_refund_request_id is not null then v_return_result:=public.settle_seller_wallet_return_charges(v_ref.order_id); end if;
 for h in select * from public.seller_wallet_holds where order_id=v_ref.order_id and status in ('held','refund_requested','released') for update
 loop
  if h.status in ('held','refund_requested') then
   insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
   select h.seller_id,w.id,h.shipment_id,h.order_id,'debit',h.gross_sale,'Product Sale Reversed For Customer Refund','refund:'||h.id::text||':held-sale-reversal'
   from public.seller_wallets w where w.seller_id=h.seller_id on conflict(reference_key) do nothing returning id into v_tx;
   if v_tx is not null then update public.seller_wallets set hold_balance=hold_balance-h.gross_sale,updated_at=now() where seller_id=h.seller_id; end if;
  elsif h.status='released' then
   insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
   select h.seller_id,w.id,h.shipment_id,h.order_id,'debit',h.gross_sale,'Released Sale Reversed For Customer Refund','refund:'||h.id::text||':released-sale-reversal'
   from public.seller_wallets w where w.seller_id=h.seller_id on conflict(reference_key) do nothing returning id into v_tx;
   if v_tx is not null then update public.seller_wallets set balance=balance-h.gross_sale,updated_at=now() where seller_id=h.seller_id; end if;
  end if;
  update public.seller_wallet_holds set status='refunded',updated_at=now() where id=h.id;
 end loop;
 if v_ref.order_refund_request_id is not null then update public.order_refund_requests set status='paid',admin_note='Razorpay refund processed',reviewed_at=now() where id=v_ref.order_refund_request_id; end if;
 if v_ref.return_request_id is not null then update public.return_requests set status='refunded',updated_at=now() where id=v_ref.return_request_id; end if;
 if v_ref.cancellation_request_id is not null then update public.orders set status='cancelled',payment_status='refunded' where id=v_ref.order_id; end if;
 return jsonb_build_object('status','finalized','refund_id',v_ref.id,'return_charge_settlement',coalesce(v_return_result,'{}'::jsonb));
end; $$;

create or replace function public.release_expired_seller_wallet_holds()
returns integer language plpgsql security definer set search_path='' as $$
declare h record; w public.seller_wallets%rowtype; v_net numeric(12,2); v_recovery numeric(12,2); v_credit numeric(12,2); v_count integer:=0;
begin
 for h in select * from public.seller_wallet_holds where status='held' and release_at<=now() and delivery_charge is not null order by release_at for update skip locked
 loop
  insert into public.seller_wallets(seller_id) values(h.seller_id) on conflict(seller_id) do nothing;
  select * into w from public.seller_wallets where seller_id=h.seller_id for update;
  v_net:=greatest(0,h.gross_sale-coalesce(h.hold_debits,0)-case when h.delivery_payer='seller' then coalesce(h.delivery_charge,0) else 0 end);
  v_recovery:=least(v_net,greatest(0,h.gross_sale-w.hold_balance)); v_credit:=v_net-v_recovery;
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
  update public.seller_wallets set balance=balance+v_credit,hold_balance=hold_balance-h.gross_sale+v_recovery,updated_at=now() where id=w.id;
  update public.seller_wallet_holds set status='released',updated_at=now() where id=h.id and status='held';
  update public.shiprocket_shipments set settlement_status=case when delivery_charge_source in ('checkout_quote_estimate','booking_rate_estimate') then 'pending_charge' else 'settled' end,updated_at=now() where id=h.shipment_id;
  v_count:=v_count+1;
 end loop; return v_count;
end; $$;

revoke all on function public.apply_seller_wallet_hold_debit(uuid,numeric,text,text,uuid) from public,anon,authenticated;
grant execute on function public.apply_seller_wallet_hold_debit(uuid,numeric,text,text,uuid) to service_role;
revoke all on function public.settle_seller_wallet_return_charges(uuid) from public,anon,authenticated;
grant execute on function public.settle_seller_wallet_return_charges(uuid) to service_role;
revoke all on function public.finalize_razorpay_customer_refund(uuid) from public,anon,authenticated;
grant execute on function public.finalize_razorpay_customer_refund(uuid) to service_role;
revoke all on function public.release_expired_seller_wallet_holds() from public,anon,authenticated;
grant execute on function public.release_expired_seller_wallet_holds() to service_role;

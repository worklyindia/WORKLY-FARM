-- Seller wallet: consume held sale funds for verified delivery and reverse-pickup
-- charges before releasing any remaining proceeds. Refund finalization reverses the
-- remaining held sale or released seller proceeds exactly once.
alter table public.seller_wallet_holds
  add column if not exists hold_debits numeric(12,2) not null default 0
  check (hold_debits >= 0);

create or replace function public.apply_seller_wallet_hold_debit(
  p_hold_id uuid,p_amount numeric,p_description text,p_reference_key text,p_return_shipment_id uuid default null
) returns jsonb language plpgsql security definer set search_path = '' as $function$
declare h public.seller_wallet_holds%rowtype; w public.seller_wallets%rowtype;
 v_amount numeric(12,2); v_from_hold numeric(12,2); v_from_available numeric(12,2); v_tx uuid;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role'
    and current_user not in ('postgres','supabase_admin') then raise exception 'Service role required'; end if;
 v_amount:=round(p_amount,2);
 if v_amount is null or v_amount<=0 then raise exception 'Wallet debit must be greater than zero'; end if;
 if nullif(btrim(coalesce(p_reference_key,'')),'') is null then raise exception 'Wallet reference key is required'; end if;
 select * into h from public.seller_wallet_holds where id=p_hold_id for update;
 if not found then raise exception 'Seller wallet hold not found'; end if;
 insert into public.seller_wallets(seller_id) values(h.seller_id) on conflict(seller_id) do nothing;
 select * into w from public.seller_wallets where seller_id=h.seller_id for update;
 v_from_hold:=case when h.status in ('held','refund_requested')
   then least(v_amount,greatest(0,h.gross_sale-coalesce(h.hold_debits,0))) else 0 end;
 v_from_available:=v_amount-v_from_hold;
 insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,return_shipment_id,
   transaction_type,amount,description,reference_key)
 values(h.seller_id,w.id,h.shipment_id,h.order_id,p_return_shipment_id,'debit',v_amount,btrim(p_description),btrim(p_reference_key))
 on conflict(reference_key) do nothing returning id into v_tx;
 if v_tx is null then return jsonb_build_object('duplicate',true,'debited',false,'amount',v_amount); end if;
 update public.seller_wallets set hold_balance=greatest(0,hold_balance-v_from_hold),
   balance=balance-v_from_available,updated_at=now() where id=w.id;
 if v_from_hold>0 then update public.seller_wallet_holds set hold_debits=hold_debits+v_from_hold,updated_at=now() where id=h.id; end if;
 return jsonb_build_object('duplicate',false,'debited',true,'amount',v_amount,'from_hold',v_from_hold,'from_available',v_from_available);
end; $function$;

create or replace function public.settle_seller_wallet_return_charges(p_order_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $function$
declare r record; v_settings public.refund_product_settings%rowtype; v_return_type text;
 v_seller_pays boolean; v_result jsonb; v_total numeric(12,2):=0; v_count integer:=0;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role'
    and current_user not in ('postgres','supabase_admin') then raise exception 'Service role required'; end if;
 select * into v_settings from public.refund_product_settings where id=1;
 for r in
  select rs.*,h.id as wallet_hold_id from public.shiprocket_return_shipments rs
  left join public.seller_wallet_holds h on h.shipment_id=(
   select sh.id from public.shiprocket_shipments sh where sh.order_id=rs.order_id and sh.seller_id=rs.seller_id
   order by sh.created_at desc limit 1)
  where rs.order_id=p_order_id and lower(coalesce(rs.current_status,'')) in ('delivered','delivery completed','successfully delivered')
   and coalesce(rs.reverse_charge,0)>0 for update of rs
 loop
  select coalesce(return_type,'seller_fault') into v_return_type from public.return_requests where id=r.return_request_id;
  v_return_type:=coalesce(v_return_type,'seller_fault');
  if v_return_type='customer_changed_mind' then
   v_seller_pays:=not coalesce(v_settings.customer_changed_mind_pays_reverse_pickup,true)
     and not coalesce(v_settings.workly_pays_reverse_pickup,false);
  else
   v_seller_pays:=coalesce(v_settings.seller_fault_pays_reverse_pickup,true)
     and not coalesce(v_settings.workly_pays_reverse_pickup,false);
  end if;
  if v_seller_pays and r.wallet_hold_id is not null then
   v_result:=public.apply_seller_wallet_hold_debit(r.wallet_hold_id,round(r.reverse_charge,2),
    'Verified Reverse Pickup Charge','return:'||r.id::text||':reverse-delivery-debit',r.id);
   if coalesce((v_result->>'debited')::boolean,false) then
    v_total:=v_total+round(r.reverse_charge,2); v_count:=v_count+1;
   end if;
  elsif v_seller_pays then
   insert into public.seller_wallets(seller_id) values(r.seller_id) on conflict(seller_id) do nothing;
   perform 1 from public.seller_wallets where seller_id=r.seller_id for update;
   insert into public.seller_wallet_transactions(seller_id,wallet_id,order_id,return_shipment_id,transaction_type,amount,description,reference_key)
   select r.seller_id,w.id,r.order_id,r.id,'debit',round(r.reverse_charge,2),'Verified Reverse Pickup Charge',
    'return:'||r.id::text||':reverse-delivery-debit' from public.seller_wallets w where w.seller_id=r.seller_id
   on conflict(reference_key) do nothing;
   if found then update public.seller_wallets set balance=balance-round(r.reverse_charge,2),updated_at=now() where seller_id=r.seller_id;
    v_total:=v_total+round(r.reverse_charge,2); v_count:=v_count+1; end if;
  end if;
 end loop;
 return jsonb_build_object('settled_shipments',v_count,'seller_debited_amount',v_total,'currency','INR');
end; $function$;

create or replace function public.release_expired_seller_wallet_holds()
returns integer language plpgsql security definer set search_path = '' as $function$
declare h record; w public.seller_wallets%rowtype; v_net numeric(12,2); v_count integer:=0;
begin
 for h in select * from public.seller_wallet_holds where status='held' and release_at<=now() and delivery_charge is not null
  order by release_at for update skip locked
 loop
  insert into public.seller_wallets(seller_id) values(h.seller_id) on conflict(seller_id) do nothing;
  select * into w from public.seller_wallets where seller_id=h.seller_id for update;
  v_net:=greatest(0,h.gross_sale-coalesce(h.hold_debits,0)-
   case when h.delivery_payer='seller' then coalesce(h.delivery_charge,0) else 0 end);
  if h.delivery_payer='seller' and coalesce(h.delivery_charge,0)>0 then
   insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
   values(h.seller_id,w.id,h.shipment_id,h.order_id,'debit',h.delivery_charge,'Delivery Charge','hold:'||h.id::text||':delivery-debit')
   on conflict(reference_key) do nothing;
  end if;
  if v_net>0 then
   insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
   values(h.seller_id,w.id,h.shipment_id,h.order_id,'credit',v_net,'Released Product Sale','hold:'||h.id::text||':sale-release')
   on conflict(reference_key) do nothing;
  end if;
  update public.seller_wallets set balance=balance+v_net,hold_balance=greatest(0,hold_balance-h.gross_sale),updated_at=now() where id=w.id;
  update public.seller_wallet_holds set status='released',updated_at=now() where id=h.id and status='held';
  update public.shiprocket_shipments set settlement_status=case when delivery_charge_source in ('checkout_quote_estimate','booking_rate_estimate') then 'pending_charge' else 'settled' end,
   updated_at=now() where id=h.shipment_id;
  v_count:=v_count+1;
 end loop;
 return v_count;
end; $function$;

create or replace function public.finalize_razorpay_customer_refund(p_refund_transaction_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $function$
declare v_ref public.refund_transactions%rowtype; h record; v_remaining_sale numeric(12,2);
 v_net_sale numeric(12,2); v_tx uuid; v_return_result jsonb;
begin
 select * into v_ref from public.refund_transactions where id=p_refund_transaction_id for update;
 if not found or v_ref.status<>'processed' then raise exception 'Only a processed Razorpay refund can be finalized'; end if;
 if v_ref.return_request_id is not null or v_ref.order_refund_request_id is not null then
  v_return_result:=public.settle_seller_wallet_return_charges(v_ref.order_id);
 end if;
 for h in select * from public.seller_wallet_holds where order_id=v_ref.order_id and status in ('held','refund_requested','released') for update
 loop
  if h.status in ('held','refund_requested') then
   if h.delivery_payer='seller' and coalesce(h.delivery_charge,0)>0 then
    perform public.apply_seller_wallet_hold_debit(h.id,h.delivery_charge,'Delivery Charge For Refunded Order',
      'refund:'||h.id::text||':delivery-debit',null);
    select * into h from public.seller_wallet_holds where id=h.id;
   end if;
   v_remaining_sale:=greatest(0,h.gross_sale-coalesce(h.hold_debits,0));
   if v_remaining_sale>0 then
    insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
    select h.seller_id,w.id,h.shipment_id,h.order_id,'debit',v_remaining_sale,'Product Sale Reversed For Customer Refund',
     'refund:'||h.id::text||':held-sale-reversal' from public.seller_wallets w where w.seller_id=h.seller_id
    on conflict(reference_key) do nothing returning id into v_tx;
    if v_tx is not null then update public.seller_wallets set hold_balance=greatest(0,hold_balance-v_remaining_sale),updated_at=now() where seller_id=h.seller_id; end if;
   end if;
  elsif h.status='released' then
   v_net_sale:=greatest(0,h.gross_sale-case when h.delivery_payer='seller' then coalesce(h.delivery_charge,0) else 0 end);
   if v_net_sale>0 then
    insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
    select h.seller_id,w.id,h.shipment_id,h.order_id,'debit',v_net_sale,'Released Sale Reversed For Customer Refund',
     'refund:'||h.id::text||':released-sale-reversal' from public.seller_wallets w where w.seller_id=h.seller_id
    on conflict(reference_key) do nothing returning id into v_tx;
    if v_tx is not null then update public.seller_wallets set balance=balance-v_net_sale,updated_at=now() where seller_id=h.seller_id; end if;
   end if;
  end if;
  update public.seller_wallet_holds set status='refunded',updated_at=now() where id=h.id;
 end loop;
 if v_ref.order_refund_request_id is not null then
  update public.order_refund_requests set status='paid',admin_note='Razorpay refund processed',reviewed_at=now() where id=v_ref.order_refund_request_id;
 end if;
 if v_ref.return_request_id is not null then update public.return_requests set status='refunded',updated_at=now() where id=v_ref.return_request_id; end if;
 if v_ref.cancellation_request_id is not null then update public.orders set status='cancelled',payment_status='refunded' where id=v_ref.order_id; end if;
 return jsonb_build_object('status','finalized','refund_id',v_ref.id,'return_charge_settlement',coalesce(v_return_result,'{}'::jsonb));
end; $function$;

revoke all on function public.apply_seller_wallet_hold_debit(uuid,numeric,text,text,uuid) from public,anon,authenticated;
grant execute on function public.apply_seller_wallet_hold_debit(uuid,numeric,text,text,uuid) to service_role;
revoke all on function public.settle_seller_wallet_return_charges(uuid) from public,anon,authenticated;
grant execute on function public.settle_seller_wallet_return_charges(uuid) to service_role;
revoke all on function public.release_expired_seller_wallet_holds() from public,anon,authenticated;
grant execute on function public.release_expired_seller_wallet_holds() to service_role;
revoke all on function public.finalize_razorpay_customer_refund(uuid) from public,anon,authenticated;
grant execute on function public.finalize_razorpay_customer_refund(uuid) to service_role;
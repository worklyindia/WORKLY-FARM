
create or replace function public.settle_seller_wallet_return_charges(p_order_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare r record; v_wallet public.seller_wallets%rowtype; v_tx uuid; v_total numeric(12,2):=0; v_count integer:=0;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' and current_user not in ('postgres','supabase_admin') then raise exception 'Service role required'; end if;
 for r in select * from public.shiprocket_return_shipments where order_id=p_order_id and lower(coalesce(current_status,'')) in ('delivered','delivery completed','successfully delivered') and coalesce(reverse_charge,0)>0 for update loop
  insert into public.seller_wallets(seller_id) values(r.seller_id) on conflict(seller_id) do nothing;
  select * into v_wallet from public.seller_wallets where seller_id=r.seller_id for update;
  insert into public.seller_wallet_transactions(seller_id,wallet_id,order_id,return_shipment_id,transaction_type,amount,description,reference_key)
  values(r.seller_id,v_wallet.id,r.order_id,r.id,'debit',round(r.reverse_charge,2),'Shiprocket Return Delivery Charge','return:'||r.id::text||':reverse-delivery-debit')
  on conflict(reference_key) do nothing returning id into v_tx;
  if v_tx is not null then update public.seller_wallets set balance=balance-round(r.reverse_charge,2),updated_at=now() where id=v_wallet.id; v_total:=v_total+round(r.reverse_charge,2); v_count:=v_count+1; end if;
  v_tx:=null;
 end loop;
 return jsonb_build_object('settled_shipments',v_count,'debited_amount',v_total,'currency','INR');
end; $$;
revoke all on function public.settle_seller_wallet_return_charges(uuid) from public,anon,authenticated;
grant execute on function public.settle_seller_wallet_return_charges(uuid) to service_role;

alter table public.seller_fulfillment_charges alter column order_id drop not null;
alter table public.seller_fulfillment_charges drop constraint if exists seller_fulfillment_charges_provider_provider_invoice_ref_charge_type_key;
alter table public.seller_fulfillment_charges drop constraint if exists seller_fulfillment_charges_invoice_scope_unique;
create unique index if not exists seller_fulfillment_charges_invoice_scope_unique
on public.seller_fulfillment_charges(provider,seller_id,provider_invoice_ref,charge_type,coalesce(order_id,'00000000-0000-0000-0000-000000000000'::uuid));

create or replace function public.apply_confirmed_seller_fulfillment_charge(
 p_seller_id uuid,p_order_id uuid,p_shipment_id uuid,p_charge_type text,p_amount numeric,
 p_provider_invoice_ref text,p_raw_charge jsonb default '{}'::jsonb
) returns jsonb language plpgsql security definer set search_path=public,auth as $$
declare v_charge_id uuid; v_wallet_id uuid; v_balance numeric;
begin
 if coalesce(auth.role(),'') <> 'service_role' then raise exception 'Service role required' using errcode='42501'; end if;
 if p_amount is null or p_amount <= 0 then raise exception 'A positive confirmed charge is required'; end if;
 if nullif(trim(p_provider_invoice_ref),'') is null then raise exception 'Provider invoice reference is required'; end if;
 if p_charge_type not in ('storage','pick_pack','fulfillment','dispatch','other') then raise exception 'Invalid fulfilment charge type'; end if;
 if p_charge_type <> 'storage' and p_order_id is null then raise exception 'Order reference is required for this charge type'; end if;
 if p_order_id is not null and not exists (
   select 1 from public.order_items oi join public.products p on p.id=oi.product_id
   where oi.order_id=p_order_id and oi.seller_id=p_seller_id and p.management_mode='workly_mart'
 ) then raise exception 'This order has no Workly Mart Managed products for this seller'; end if;
 if p_shipment_id is not null and not exists (
   select 1 from public.shiprocket_shipments s where s.id=p_shipment_id and s.seller_id=p_seller_id
     and (p_order_id is null or s.order_id=p_order_id)
 ) then raise exception 'Shipment does not match seller/order'; end if;
 insert into public.seller_fulfillment_charges(seller_id,order_id,shipment_id,charge_type,amount,provider_invoice_ref,raw_charge)
 values(p_seller_id,p_order_id,p_shipment_id,p_charge_type,round(p_amount,2),trim(p_provider_invoice_ref),coalesce(p_raw_charge,'{}'::jsonb))
 on conflict do nothing returning id into v_charge_id;
 if v_charge_id is null then
  select id into v_charge_id from public.seller_fulfillment_charges
   where provider='shiprocket_fulfillment' and seller_id=p_seller_id and provider_invoice_ref=trim(p_provider_invoice_ref)
    and charge_type=p_charge_type and order_id is not distinct from p_order_id;
  return jsonb_build_object('applied',false,'duplicate',true,'charge_id',v_charge_id);
 end if;
 select id,balance into v_wallet_id,v_balance from public.seller_wallets where seller_id=p_seller_id for update;
 if v_wallet_id is null then
  insert into public.seller_wallets(seller_id,balance,hold_balance,currency) values(p_seller_id,0,0,'INR')
  returning id,balance into v_wallet_id,v_balance;
 end if;
 update public.seller_wallets set balance=round(balance-round(p_amount,2),2),updated_at=now() where id=v_wallet_id;
 insert into public.seller_wallet_transactions(seller_id,wallet_id,order_id,shipment_id,transaction_type,amount,description,reference_key)
 values(p_seller_id,v_wallet_id,p_order_id,p_shipment_id,'debit',round(p_amount,2),
  'Shiprocket Fulfilment '||initcap(replace(p_charge_type,'_',' '))||' Charge',
  'shiprocket-fulfillment:'||v_charge_id::text);
 return jsonb_build_object('applied',true,'duplicate',false,'charge_id',v_charge_id,'debited_amount',round(p_amount,2));
end; $$;
revoke all on function public.apply_confirmed_seller_fulfillment_charge(uuid,uuid,uuid,text,numeric,text,jsonb) from public,anon,authenticated;
grant execute on function public.apply_confirmed_seller_fulfillment_charge(uuid,uuid,uuid,text,numeric,text,jsonb) to service_role;

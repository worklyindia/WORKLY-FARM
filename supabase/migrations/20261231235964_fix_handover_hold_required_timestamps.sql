create or replace function public.hold_seller_wallet_on_carrier_handover(p_shipment_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
 sh public.shiprocket_shipments%rowtype;
 v_payer text;
 v_sale numeric(12,2);
 v_units numeric;
 v_charge numeric(12,2);
 v_seller_charge numeric(12,2);
 v_customer_share numeric(12,2);
 v_split jsonb;
 v_customer_percent numeric(5,2);
 v_seller_percent numeric(5,2);
 v_workly_percent numeric(5,2);
 v_wallet public.seller_wallets%rowtype;
 v_hold public.seller_wallet_holds%rowtype;
 v_inserted uuid;
 v_debit uuid;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role'
    and current_user not in ('postgres','supabase_admin') then
   raise exception 'Service role required';
 end if;

 select * into sh from public.shiprocket_shipments where id=p_shipment_id for update;
 if not found then raise exception 'Shipment not found'; end if;
 if not (
   lower(coalesce(sh.current_status,'')) like '%picked up%'
   or lower(coalesce(sh.current_status,'')) like '%pickup completed%'
   or lower(coalesce(sh.current_status,'')) like '%in transit%'
   or lower(coalesce(sh.current_status,'')) like '%shipment collected%'
   or lower(coalesce(sh.current_status,''))='shipped'
 ) then raise exception 'Carrier handover is not confirmed'; end if;
 if sh.seller_id is null then raise exception 'Shipment seller is missing'; end if;

 select coalesce((
   select e.value->>'delivery_payer'
   from public.orders o,jsonb_array_elements(coalesce(o.delivery_quote->'rates','[]'::jsonb)) e(value)
   where o.id=sh.order_id and e.value->>'seller_id'=sh.seller_id::text limit 1
 ),sp.delivery_charge_payer,'seller')
 into v_payer
 from public.seller_profiles sp where sp.id=sh.seller_id;

 select delivery_quote->'delivery_cost_split' into v_split
 from public.orders where id=sh.order_id;

 v_customer_percent:=coalesce(
   nullif(sh.delivery_charge_breakdown->'split_rule'->>'customer_percent','')::numeric,
   nullif(v_split->>'customer_percent','')::numeric,25
 );
 v_seller_percent:=coalesce(
   nullif(sh.delivery_charge_breakdown->'split_rule'->>'seller_percent','')::numeric,
   nullif(v_split->>'seller_percent','')::numeric,50
 );
 v_workly_percent:=coalesce(
   nullif(sh.delivery_charge_breakdown->'split_rule'->>'workly_mart_percent','')::numeric,
   nullif(v_split->>'workly_mart_percent','')::numeric,25
 );
 if abs(v_customer_percent+v_seller_percent+v_workly_percent-100)>0.001 then
   raise exception 'Invalid saved delivery split on order';
 end if;

 v_units:=greatest(coalesce(nullif(sh.raw_tracking #>> '{package_details,units}','')::numeric,1),1);
 if sh.order_item_id is not null then
   select (oi.unit_price*v_units)::numeric(12,2) into v_sale
   from public.order_items oi
   where oi.id=sh.order_item_id and oi.order_id=sh.order_id and oi.seller_id=sh.seller_id;
 end if;
 if v_sale is null then
   select coalesce(sum(oi.quantity*oi.unit_price),0)::numeric(12,2) into v_sale
   from public.order_items oi
   where oi.order_id=sh.order_id and oi.seller_id=sh.seller_id;
 end if;
 if v_sale<=0 then raise exception 'No seller parcel item amount found'; end if;

 v_charge:=sh.delivery_charge;
 if v_charge is null then
   select case
     when nullif(e.value->>'parcel_count','') is null
       then (e.value->>'estimated_charge')::numeric
     else round((e.value->>'estimated_charge')::numeric/greatest((e.value->>'parcel_count')::integer,1),2)
   end
   into v_charge
   from public.orders o,jsonb_array_elements(coalesce(o.delivery_quote->'rates','[]'::jsonb)) e(value)
   where o.id=sh.order_id and e.value->>'seller_id'=sh.seller_id::text
   limit 1;

   if v_charge is not null then
     update public.shiprocket_shipments
     set delivery_charge=v_charge,delivery_charge_source='checkout_quote_estimate',updated_at=now()
     where id=sh.id and delivery_charge is null;
   end if;
 end if;

 v_customer_share:=coalesce(nullif(sh.delivery_charge_breakdown->>'customer_share_locked_at_checkout','')::numeric,0);
 v_seller_charge:=case
   when v_charge is null then null
   when v_payer='shared' then least(
     round(v_charge*v_seller_percent/100,2),
     greatest(0,round(v_charge-v_customer_share,2))
   )
   when v_payer='customer' then 0
   else v_charge
 end;

 insert into public.seller_wallets(seller_id)
 values(sh.seller_id) on conflict(seller_id) do nothing;
 select * into v_wallet from public.seller_wallets where seller_id=sh.seller_id for update;

 insert into public.seller_wallet_holds(
   shipment_id,order_id,seller_id,gross_sale,delivery_charge,delivery_payer,status,delivered_at,release_at
 )
 values(
   p_shipment_id,sh.order_id,sh.seller_id,v_sale,v_seller_charge,
   case when coalesce(v_seller_charge,0)>0 then 'seller' else 'customer' end,
   'in_transit',now(),now()+interval '24 hours'
 )
 on conflict(shipment_id) do nothing
 returning id into v_inserted;

 if v_inserted is not null then
   update public.seller_wallets
   set hold_balance=hold_balance+v_sale,updated_at=now()
   where id=v_wallet.id;

   if coalesce(v_seller_charge,0)>0 then
     insert into public.seller_wallet_transactions(
       seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key
     )
     values(
       sh.seller_id,v_wallet.id,p_shipment_id,sh.order_id,'debit',v_seller_charge,
       'Outbound Delivery Charge At Carrier Handover','hold:'||v_inserted::text||':delivery-debit'
     )
     on conflict(reference_key) do nothing
     returning id into v_debit;

     if v_debit is not null then
       update public.seller_wallets
       set hold_balance=hold_balance-v_seller_charge,updated_at=now()
       where id=v_wallet.id;
       update public.seller_wallet_holds
       set hold_debits=coalesce(hold_debits,0)+v_seller_charge,updated_at=now()
       where id=v_inserted;
     end if;
   end if;
 end if;

 select * into v_hold from public.seller_wallet_holds where shipment_id=p_shipment_id;
 return jsonb_build_object(
   'held',true,'created',v_inserted is not null,'seller_sale',v_sale,
   'delivery_payer',case when coalesce(v_seller_charge,0)>0 then 'seller' else 'customer' end,
   'seller_delivery_share_estimate',v_seller_charge,'hold_status',v_hold.status,
   'release_clock','starts_after_delivery_plus_24_hours'
 );
end;
$function$;
-- Move seller sale from Pending Sales to Hold Balance at carrier-confirmed handover.
-- The 24-hour refund clock still starts only after delivery.

create or replace function public.hold_seller_wallet_on_carrier_handover(p_shipment_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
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
begin
  if coalesce(current_setting('request.jwt.claim.role',true),'') <> 'service_role'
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
    or lower(coalesce(sh.current_status,'')) = 'shipped'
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

  v_customer_percent:=coalesce(nullif(sh.delivery_charge_breakdown->'split_rule'->>'customer_percent','')::numeric,nullif(v_split->>'customer_percent','')::numeric,25);
  v_seller_percent:=coalesce(nullif(sh.delivery_charge_breakdown->'split_rule'->>'seller_percent','')::numeric,nullif(v_split->>'seller_percent','')::numeric,50);
  v_workly_percent:=coalesce(nullif(sh.delivery_charge_breakdown->'split_rule'->>'workly_mart_percent','')::numeric,nullif(v_split->>'workly_mart_percent','')::numeric,25);
  if abs(v_customer_percent+v_seller_percent+v_workly_percent-100)>0.001 then raise exception 'Invalid saved delivery split on order'; end if;

  v_units:=greatest(coalesce(nullif(sh.raw_tracking #>> '{package_details,units}','')::numeric,1),1);
  if sh.order_item_id is not null then
    select (oi.unit_price*v_units)::numeric(12,2) into v_sale
    from public.order_items oi where oi.id=sh.order_item_id and oi.order_id=sh.order_id and oi.seller_id=sh.seller_id;
  end if;
  if v_sale is null then
    select coalesce(sum(oi.quantity*oi.unit_price),0)::numeric(12,2) into v_sale
    from public.order_items oi where oi.order_id=sh.order_id and oi.seller_id=sh.seller_id;
  end if;
  if v_sale<=0 then raise exception 'No seller parcel item amount found'; end if;

  v_charge:=sh.delivery_charge;
  v_customer_share:=coalesce(nullif(sh.delivery_charge_breakdown->>'customer_share_locked_at_checkout','')::numeric,0);
  v_seller_charge:=case
    when v_charge is null then null
    when v_payer='shared' then least(round(v_charge*v_seller_percent/100,2),greatest(0,round(v_charge-v_customer_share,2)))
    when v_payer='customer' then 0
    else v_charge
  end;

  insert into public.seller_wallets(seller_id) values(sh.seller_id)
  on conflict(seller_id) do nothing;
  select * into v_wallet from public.seller_wallets where seller_id=sh.seller_id for update;

  insert into public.seller_wallet_holds(
    shipment_id,order_id,seller_id,gross_sale,delivery_charge,delivery_payer,status,delivered_at,release_at
  ) values(
    p_shipment_id,sh.order_id,sh.seller_id,v_sale,v_seller_charge,
    case when coalesce(v_seller_charge,0)>0 then 'seller' else 'customer' end,
    'in_transit',null,null
  )
  on conflict(shipment_id) do nothing
  returning id into v_inserted;

  if v_inserted is not null then
    update public.seller_wallets set hold_balance=hold_balance+v_sale,updated_at=now()
    where id=v_wallet.id;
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

-- When the carrier later confirms delivery, start the 24-hour refund window.
do $patch$
declare
  definition text;
  old_text text := E'if found then\n    if v_seller_charge is not null and v_hold.delivery_charge is distinct from v_seller_charge then';
  new_text text := E'if found then\n    if v_hold.status=''in_transit'' then\n      update public.seller_wallet_holds\n      set status=''held'', delivered_at=v_delivered, release_at=v_delivered+interval ''24 hours'', updated_at=now()\n      where id=v_hold.id;\n    end if;\n    if v_seller_charge is not null and v_hold.delivery_charge is distinct from v_seller_charge then';
begin
  select pg_get_functiondef('public.settle_seller_wallet_for_shipment(uuid,numeric)'::regprocedure) into definition;
  if position(old_text in definition)=0 then
    if position('set status=''held'', delivered_at=v_delivered' in definition)=0 then
      raise exception 'Could not safely patch delivery settlement function';
    end if;
  else
    definition:=replace(definition,old_text,new_text);
    execute definition;
  end if;
end;
$patch$;

revoke all on function public.hold_seller_wallet_on_carrier_handover(uuid) from public,anon,authenticated;
grant execute on function public.hold_seller_wallet_on_carrier_handover(uuid) to service_role;


-- Allow the explicit in-transit state while preventing early release.
alter table public.seller_wallet_holds
  drop constraint if exists seller_wallet_holds_status_check;
alter table public.seller_wallet_holds
  add constraint seller_wallet_holds_status_check
  check (status = any (array['in_transit','held','refund_requested','released','refunded']::text[]));


-- Return requests can be marked picked_up only after a carrier handover webhook.
alter table public.return_requests
  drop constraint if exists return_requests_status_check;
alter table public.return_requests
  add constraint return_requests_status_check
  check (status = any (array['requested','approved','rejected','pickup_scheduled','picked_up','received','refund_pending','refunded','closed']::text[]));


-- If the final outbound carrier invoice arrives after a refund has already
-- finalized, reconcile the difference against Hold Balance (including negative).
do $invoice_adjust$
declare
  definition text;
  old_debit text := 'if v_hold.status=''released'' and v_hold.delivery_payer=''seller'' then';
  new_debit text := 'if v_hold.status in (''released'',''refunded'') and v_hold.delivery_payer=''seller'' then';
  old_balance_debit text := 'if found then update public.seller_wallets set balance=balance-v_delta,updated_at=now() where id=v_wallet.id; end if;';
  new_balance_debit text := 'if found then if v_hold.status=''refunded'' then update public.seller_wallets set hold_balance=hold_balance-v_delta,updated_at=now() where id=v_wallet.id; else update public.seller_wallets set balance=balance-v_delta,updated_at=now() where id=v_wallet.id; end if; end if;';
  old_balance_credit text := 'if found then update public.seller_wallets set balance=balance+abs(v_delta),updated_at=now() where id=v_wallet.id; end if;';
  new_balance_credit text := 'if found then if v_hold.status=''refunded'' then update public.seller_wallets set hold_balance=hold_balance+abs(v_delta),updated_at=now() where id=v_wallet.id; else update public.seller_wallets set balance=balance+abs(v_delta),updated_at=now() where id=v_wallet.id; end if; end if;';
begin
  select pg_get_functiondef('public.settle_seller_wallet_for_shipment(uuid,numeric)'::regprocedure) into definition;
  if position(old_debit in definition)=0 then
    if position(new_debit in definition)=0 then raise exception 'Outbound invoice adjustment condition not found'; end if;
  else
    definition:=replace(definition,old_debit,new_debit);
  end if;
  if position(old_balance_debit in definition)>0 then definition:=replace(definition,old_balance_debit,new_balance_debit); end if;
  if position(old_balance_credit in definition)>0 then definition:=replace(definition,old_balance_credit,new_balance_credit); end if;
  execute definition;
end;
$invoice_adjust$;

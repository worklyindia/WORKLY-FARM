alter table public.return_requests
  add column if not exists return_type text not null default 'seller_fault';
alter table public.return_requests
  drop constraint if exists return_requests_return_type_check;
alter table public.return_requests
  add constraint return_requests_return_type_check
  check (return_type in ('customer_changed_mind','seller_fault'));

create or replace function public.settle_seller_wallet_return_charges(p_order_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $function$
declare
  r record; v_wallet public.seller_wallets%rowtype; v_tx uuid;
  v_total numeric(12,2):=0; v_count integer:=0;
  v_settings public.refund_product_settings%rowtype; v_return_type text; v_seller_pays boolean;
begin
  if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role'
     and current_user not in ('postgres','supabase_admin') then raise exception 'Service role required'; end if;
  select * into v_settings from public.refund_product_settings where id=1;
  for r in select * from public.shiprocket_return_shipments
    where order_id=p_order_id
      and lower(coalesce(current_status,'')) in ('delivered','delivery completed','successfully delivered')
      and coalesce(reverse_charge,0)>0 for update
  loop
    select coalesce(return_type,'seller_fault') into v_return_type
    from public.return_requests where id=r.return_request_id;
    v_return_type:=coalesce(v_return_type,'seller_fault');
    if v_return_type='customer_changed_mind' then
      v_seller_pays:=not coalesce(v_settings.customer_changed_mind_pays_reverse_pickup,true)
        and not coalesce(v_settings.workly_pays_reverse_pickup,false);
    else
      v_seller_pays:=coalesce(v_settings.seller_fault_pays_reverse_pickup,true)
        and not coalesce(v_settings.workly_pays_reverse_pickup,false);
    end if;
    if v_seller_pays then
      insert into public.seller_wallets(seller_id) values(r.seller_id) on conflict(seller_id) do nothing;
      select * into v_wallet from public.seller_wallets where seller_id=r.seller_id for update;
      insert into public.seller_wallet_transactions(
        seller_id,wallet_id,order_id,return_shipment_id,transaction_type,amount,description,reference_key
      ) values (r.seller_id,v_wallet.id,r.order_id,r.id,'debit',round(r.reverse_charge,2),
        'Verified Reverse Pickup Charge','return:'||r.id::text||':reverse-delivery-debit')
      on conflict(reference_key) do nothing returning id into v_tx;
      if v_tx is not null then
        update public.seller_wallets set balance=balance-round(r.reverse_charge,2),updated_at=now() where id=v_wallet.id;
        v_total:=v_total+round(r.reverse_charge,2); v_count:=v_count+1;
      end if;
      v_tx:=null;
    end if;
  end loop;
  return jsonb_build_object('settled_shipments',v_count,'seller_debited_amount',v_total,'currency','INR');
end; $function$;

create or replace function public.reconcile_shiprocket_return_charge(
  p_return_shipment_id uuid,p_actual_charge numeric,p_invoice_ref text
) returns jsonb language plpgsql security definer set search_path = '' as $function$
declare v_return public.shiprocket_return_shipments%rowtype; v_settlement jsonb;
begin
  if coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role'
     and current_user not in ('postgres', 'supabase_admin') then raise exception 'Service role required'; end if;
  if p_actual_charge is null or p_actual_charge < 0 or p_actual_charge >= 1000000000 then
    raise exception 'Invalid verified return courier charge'; end if;
  if nullif(btrim(coalesce(p_invoice_ref, '')), '') is null then raise exception 'Courier invoice/reference is required'; end if;
  select * into v_return from public.shiprocket_return_shipments where id=p_return_shipment_id for update;
  if not found then raise exception 'Return shipment not found'; end if;
  if v_return.reverse_charge is not null then
    if v_return.reverse_charge<>round(p_actual_charge,2) then
      raise exception 'Return shipment charge is already reconciled with a different invoice amount; use a controlled adjustment.';
    end if;
    return jsonb_build_object('reconciled',true,'duplicate',true,'charge',v_return.reverse_charge,'invoice_ref',v_return.charge_invoice_ref);
  end if;
  update public.shiprocket_return_shipments set reverse_charge=round(p_actual_charge,2),
    charge_invoice_ref=btrim(p_invoice_ref),charge_source='shiprocket_invoice_verified',
    charge_confirmed_at=now(),updated_at=now() where id=p_return_shipment_id;
  v_settlement:=public.settle_seller_wallet_return_charges(v_return.order_id);
  return jsonb_build_object('reconciled',true,'duplicate',false,'charge',round(p_actual_charge,2),
    'settlement',v_settlement,'invoice_ref',btrim(p_invoice_ref));
end; $function$;

revoke all on function public.settle_seller_wallet_return_charges(uuid) from public,anon,authenticated;
revoke all on function public.reconcile_shiprocket_return_charge(uuid,numeric,text) from public,anon,authenticated;
grant execute on function public.settle_seller_wallet_return_charges(uuid) to service_role;
grant execute on function public.reconcile_shiprocket_return_charge(uuid,numeric,text) to service_role;

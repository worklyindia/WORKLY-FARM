create or replace function public.settle_seller_wallet_for_shipment(p_shipment_id uuid, p_delivery_charge numeric)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_shipment public.shiprocket_shipments%rowtype;
  v_payer text;
  v_sale numeric(12,2);
  v_units numeric;
  v_charge numeric(12,2);
  v_source text;
  v_wallet public.seller_wallets%rowtype;
  v_delivered timestamptz;
  v_hold public.seller_wallet_holds%rowtype;
  v_delta numeric(12,2);
begin
  if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role'
    and current_user not in ('postgres','supabase_admin') then
    raise exception 'Service role required';
  end if;

  select * into v_shipment
  from public.shiprocket_shipments
  where id=p_shipment_id
  for update;
  if not found then raise exception 'Shipment not found'; end if;
  if lower(coalesce(v_shipment.current_status,'')) not in ('delivered','delivery completed','successfully delivered') then
    raise exception 'Shipment is not delivered';
  end if;
  if v_shipment.seller_id is null then raise exception 'Shipment seller is missing'; end if;
  if p_delivery_charge is not null and (p_delivery_charge<0 or p_delivery_charge>=1000000000) then
    raise exception 'Invalid actual delivery charge';
  end if;

  select coalesce(
    (select e.value->>'delivery_payer'
     from public.orders o,
          jsonb_array_elements(coalesce(o.delivery_quote->'rates','[]'::jsonb)) as e(value)
     where o.id=v_shipment.order_id
       and e.value->>'seller_id'=v_shipment.seller_id::text
     limit 1),
    sp.delivery_charge_payer,
    'seller'
  )
  into v_payer
  from public.seller_profiles sp
  where sp.id=v_shipment.seller_id;

  v_units:=coalesce(nullif(v_shipment.raw_tracking #>> '{package_details,units}','')::numeric,1);
  if v_shipment.order_item_id is not null then
    select (oi.unit_price*v_units)::numeric(12,2)
    into v_sale
    from public.order_items oi
    where oi.id=v_shipment.order_item_id
      and oi.order_id=v_shipment.order_id
      and oi.seller_id=v_shipment.seller_id;
  end if;
  if v_sale is null then
    select coalesce(sum(oi.quantity*oi.unit_price),0)::numeric(12,2)
    into v_sale
    from public.order_items oi
    where oi.order_id=v_shipment.order_id
      and oi.seller_id=v_shipment.seller_id;
  end if;
  if v_sale<=0 then raise exception 'No seller parcel item amount found'; end if;

  v_charge:=p_delivery_charge;
  v_source:=case when p_delivery_charge is not null then 'shiprocket_invoice_admin_verified' else null end;
  if v_charge is null then
    v_charge:=v_shipment.delivery_charge;
    if v_charge is not null then
      v_source:=coalesce(v_shipment.delivery_charge_source,'booking_rate_estimate');
    else
      select case
        when nullif(e.value->>'parcel_count','') is null
          then (e.value->>'estimated_charge')::numeric
        else round(
          (e.value->>'estimated_charge')::numeric
          / greatest((e.value->>'parcel_count')::integer,1),
          2
        )
      end
      into v_charge
      from public.orders o,
           jsonb_array_elements(coalesce(o.delivery_quote->'rates','[]'::jsonb)) as e(value)
      where o.id=v_shipment.order_id
        and e.value->>'seller_id'=v_shipment.seller_id::text
      limit 1;
      v_source:='checkout_quote_estimate';
    end if;
  end if;

  v_delivered:=coalesce(v_shipment.delivered_at,now());
  insert into public.seller_wallets(seller_id)
  values(v_shipment.seller_id)
  on conflict(seller_id) do nothing;
  select * into v_wallet
  from public.seller_wallets
  where seller_id=v_shipment.seller_id
  for update;
  select * into v_hold
  from public.seller_wallet_holds
  where shipment_id=p_shipment_id
  for update;

  if found then
    if p_delivery_charge is not null and v_hold.delivery_charge is distinct from p_delivery_charge then
      if v_hold.status='released' and v_hold.delivery_payer='seller' then
        v_delta:=p_delivery_charge-coalesce(v_hold.delivery_charge,0);
        if v_delta>0 then
          insert into public.seller_wallet_transactions(
            seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key
          )
          values(
            v_hold.seller_id,v_wallet.id,v_hold.shipment_id,v_hold.order_id,
            'debit',v_delta,'Final Delivery Charge Adjustment',
            'hold:'||v_hold.id::text||':invoice-adjustment'
          )
          on conflict(reference_key) do nothing;
          if found then
            update public.seller_wallets
            set balance=balance-v_delta,updated_at=now()
            where id=v_wallet.id;
          end if;
        elsif v_delta<0 then
          insert into public.seller_wallet_transactions(
            seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key
          )
          values(
            v_hold.seller_id,v_wallet.id,v_hold.shipment_id,v_hold.order_id,
            'credit',abs(v_delta),'Final Delivery Charge Adjustment',
            'hold:'||v_hold.id::text||':invoice-adjustment'
          )
          on conflict(reference_key) do nothing;
          if found then
            update public.seller_wallets
            set balance=balance+abs(v_delta),updated_at=now()
            where id=v_wallet.id;
          end if;
        end if;
      end if;
      update public.seller_wallet_holds
      set delivery_charge=p_delivery_charge,updated_at=now()
      where id=v_hold.id;
    end if;
  else
    insert into public.seller_wallet_holds(
      shipment_id,order_id,seller_id,gross_sale,delivery_charge,delivery_payer,status,delivered_at,release_at
    )
    values(
      p_shipment_id,v_shipment.order_id,v_shipment.seller_id,v_sale,v_charge,v_payer,
      'held',v_delivered,v_delivered+interval '24 hours'
    );
    update public.seller_wallets
    set hold_balance=hold_balance+v_sale,updated_at=now()
    where id=v_wallet.id;
  end if;

  update public.shiprocket_shipments
  set delivery_charge=v_charge,
      delivery_charge_source=case
        when p_delivery_charge is not null then 'shiprocket_invoice_admin_verified'
        when v_charge is not null then coalesce(v_source,'checkout_quote_estimate')
        else null
      end,
      settlement_status=case
        when p_delivery_charge is null or v_charge is null then 'pending_charge'
        else 'settled'
      end,
      delivered_at=v_delivered,
      settlement_error=case
        when p_delivery_charge is null then 'Using booking estimate until final carrier invoice is verified'
        else null
      end,
      updated_at=now()
  where id=p_shipment_id;

  return jsonb_build_object(
    'held',true,
    'seller_sale',v_sale,
    'parcel_units',v_units,
    'delivery_payer',v_payer,
    'delivery_charge',v_charge,
    'charge_source',v_source,
    'release_at',v_delivered+interval '24 hours'
  );
end;
$function$;

create or replace function public.release_expired_seller_wallet_holds()
returns integer
language plpgsql
security definer
set search_path to ''
as $function$
declare
  h record;
  v_wallet public.seller_wallets%rowtype;
  v_net numeric(12,2);
  v_count integer:=0;
begin
  for h in
    select *
    from public.seller_wallet_holds
    where status='held'
      and release_at<=now()
      and delivery_charge is not null
    order by release_at
    for update skip locked
  loop
    insert into public.seller_wallets(seller_id)
    values(h.seller_id)
    on conflict(seller_id) do nothing;
    select * into v_wallet
    from public.seller_wallets
    where seller_id=h.seller_id
    for update;

    v_net:=h.gross_sale-case when h.delivery_payer='seller' then coalesce(h.delivery_charge,0) else 0 end;

    if h.delivery_payer='seller' and h.delivery_charge>0 then
      insert into public.seller_wallet_transactions(
        seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key
      )
      values(
        h.seller_id,v_wallet.id,h.shipment_id,h.order_id,
        'debit',h.delivery_charge,'Delivery Charge',
        'hold:'||h.id::text||':delivery-debit'
      )
      on conflict(reference_key) do nothing;
    end if;

    if v_net>0 then
      insert into public.seller_wallet_transactions(
        seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key
      )
      values(
        h.seller_id,v_wallet.id,h.shipment_id,h.order_id,
        'credit',v_net,'Released Product Sale',
        'hold:'||h.id::text||':sale-release'
      )
      on conflict(reference_key) do nothing;
    end if;

    update public.seller_wallets
    set balance=balance+v_net,
        hold_balance=greatest(0,hold_balance-h.gross_sale),
        updated_at=now()
    where id=v_wallet.id;

    update public.seller_wallet_holds
    set status='released',updated_at=now()
    where id=h.id and status='held';

    update public.shiprocket_shipments
    set settlement_status=case
          when delivery_charge_source in ('checkout_quote_estimate','booking_rate_estimate') then 'pending_charge'
          else 'settled'
        end,
        updated_at=now()
    where id=h.shipment_id;

    v_count:=v_count+1;
  end loop;
  return v_count;
end;
$function$;

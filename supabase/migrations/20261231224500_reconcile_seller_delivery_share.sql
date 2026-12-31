-- Use the seller-specific checkout quote as the handover-time estimate when
-- the carrier booking row has not yet populated delivery_charge.
-- Also reconcile a seller share at delivery if the handover estimate was unavailable.
DO $migration$
DECLARE
  v_def text;
  v_old text;
  v_new text;
BEGIN
  SELECT pg_get_functiondef('public.hold_seller_wallet_on_carrier_handover(uuid)'::regprocedure)
  INTO v_def;

  v_old := 'v_charge:=sh.delivery_charge; v_customer_share:=coalesce(nullif(sh.delivery_charge_breakdown->>''customer_share_locked_at_checkout'','''')::numeric,0);';
  v_new := $replacement$
  v_charge:=sh.delivery_charge;
  if v_charge is null then
    select case
      when nullif(e.value->>'parcel_count','') is null
        then (e.value->>'estimated_charge')::numeric
      else round((e.value->>'estimated_charge')::numeric/greatest((e.value->>'parcel_count')::integer,1),2)
    end
    into v_charge
    from public.orders o,
         jsonb_array_elements(coalesce(o.delivery_quote->'rates','[]'::jsonb)) e(value)
    where o.id=sh.order_id and e.value->>'seller_id'=sh.seller_id::text
    limit 1;

    if v_charge is not null then
      update public.shiprocket_shipments
      set delivery_charge=v_charge,
          delivery_charge_source='checkout_quote_estimate',
          updated_at=now()
      where id=sh.id and delivery_charge is null;
    end if;
  end if;
  v_customer_share:=coalesce(nullif(sh.delivery_charge_breakdown->>'customer_share_locked_at_checkout','')::numeric,0);
$replacement$;

  IF position(v_old in v_def)=0 THEN
    RAISE EXCEPTION 'Could not safely locate handover charge calculation; migration aborted';
  END IF;
  v_def := replace(v_def,v_old,v_new);
  EXECUTE v_def;
END;
$migration$;

DO $migration$
DECLARE
  v_def text;
  v_old text;
  v_new text;
BEGIN
  SELECT pg_get_functiondef('public.settle_seller_wallet_for_shipment(uuid,numeric)'::regprocedure)
  INTO v_def;

  v_old := 'if v_hold.status in (''in_transit'',''held'',''released'',''refunded'') and v_hold.delivery_payer=''seller'' then';
  v_new := 'if v_hold.status in (''in_transit'',''held'',''released'',''refunded'') and (v_hold.delivery_payer=''seller'' or coalesce(v_seller_charge,0)>0) then';

  IF position(v_old in v_def)=0 THEN
    RAISE EXCEPTION 'Could not safely locate delivery invoice reconciliation condition; migration aborted';
  END IF;
  v_def := replace(v_def,v_old,v_new);
  EXECUTE v_def;
END;
$migration$;

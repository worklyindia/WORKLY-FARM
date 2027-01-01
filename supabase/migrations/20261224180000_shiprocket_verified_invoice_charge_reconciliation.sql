alter table public.shiprocket_shipments
 add column if not exists delivery_charge_invoice_ref text,
 add column if not exists delivery_charge_source text,
 add column if not exists delivery_charge_confirmed_at timestamptz,
 add column if not exists delivery_charge_confirmed_by uuid,
 add column if not exists delivery_charge_breakdown jsonb not null default '{}'::jsonb;

create or replace function public.reconcile_seller_wallet_shipment_charge(
 p_shipment_id uuid,p_delivery_charge numeric,p_invoice_ref text,p_breakdown jsonb,p_confirmed_by uuid
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_result jsonb; v_existing public.shiprocket_shipments%rowtype;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception 'Service role required'; end if;
 if p_delivery_charge is null or p_delivery_charge<0 or p_delivery_charge>=1000000000 then raise exception 'Enter a valid verified invoice charge'; end if;
 if nullif(btrim(p_invoice_ref),'') is null then raise exception 'Shiprocket invoice/reference number is required'; end if;
 if p_confirmed_by is null then raise exception 'Admin identity is required'; end if;
 select * into v_existing from public.shiprocket_shipments where id=p_shipment_id for update;
 if not found then raise exception 'Shipment not found'; end if;
 if v_existing.settlement_status='settled' and v_existing.delivery_charge is distinct from p_delivery_charge then raise exception 'This shipment was already settled with a different amount. Contact support for a controlled adjustment.'; end if;
 v_result:=public.settle_seller_wallet_for_shipment(p_shipment_id,p_delivery_charge);
 update public.shiprocket_shipments set delivery_charge_invoice_ref=btrim(p_invoice_ref),delivery_charge_source='shiprocket_invoice_admin_verified',delivery_charge_confirmed_at=now(),delivery_charge_confirmed_by=p_confirmed_by,delivery_charge_breakdown=coalesce(p_breakdown,'{}'::jsonb),updated_at=now() where id=p_shipment_id and settlement_status='settled';
 if not found then raise exception 'Wallet settlement was not completed'; end if;
 return v_result||jsonb_build_object('invoice_ref',btrim(p_invoice_ref),'confirmed',true);
end; $$;
revoke all on function public.reconcile_seller_wallet_shipment_charge(uuid,numeric,text,jsonb,uuid) from public,anon,authenticated;
grant execute on function public.reconcile_seller_wallet_shipment_charge(uuid,numeric,text,jsonb,uuid) to service_role;
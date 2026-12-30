create table if not exists public.shiprocket_return_shipments (
  id uuid primary key default gen_random_uuid(),
  return_request_id uuid not null references public.return_requests(id) on delete restrict,
  order_id uuid not null references public.orders(id) on delete restrict,
  seller_id uuid not null references public.seller_profiles(id) on delete restrict,
  shiprocket_order_id text,
  shipment_id text,
  awb_code text,
  current_status text not null default 'return_pending',
  reverse_charge numeric(12,2),
  charge_invoice_ref text,
  charge_source text,
  charge_confirmed_at timestamptz,
  charge_confirmed_by uuid,
  raw_payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(return_request_id, seller_id),
  check (reverse_charge is null or reverse_charge >= 0)
);

create index if not exists shiprocket_return_shipments_order_idx
  on public.shiprocket_return_shipments(order_id);
create index if not exists shiprocket_return_shipments_return_idx
  on public.shiprocket_return_shipments(return_request_id);

alter table public.shiprocket_return_shipments enable row level security;

alter table public.seller_wallet_transactions
  add column if not exists return_shipment_id uuid
  references public.shiprocket_return_shipments(id) on delete restrict;

create index if not exists seller_wallet_transactions_return_shipment_idx
  on public.seller_wallet_transactions(return_shipment_id)
  where return_shipment_id is not null;

create or replace function public.reconcile_shiprocket_return_charge(
  p_return_shipment_id uuid,
  p_actual_charge numeric,
  p_invoice_ref text
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_return public.shiprocket_return_shipments%rowtype;
  v_wallet public.seller_wallets%rowtype;
  v_tx uuid;
begin
  if coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role'
     and current_user not in ('postgres', 'supabase_admin') then
    raise exception 'Service role required';
  end if;

  if p_actual_charge is null or p_actual_charge < 0 or p_actual_charge >= 1000000000 then
    raise exception 'Invalid verified Shiprocket return charge';
  end if;
  if nullif(btrim(coalesce(p_invoice_ref, '')), '') is null then
    raise exception 'Shiprocket invoice/reference is required';
  end if;

  select * into v_return
  from public.shiprocket_return_shipments
  where id = p_return_shipment_id
  for update;
  if not found then raise exception 'Return shipment not found'; end if;

  if v_return.reverse_charge is not null then
    if v_return.reverse_charge <> round(p_actual_charge, 2) then
      raise exception 'Return shipment charge is already reconciled with a different invoice amount; use a controlled adjustment.';
    end if;
    return jsonb_build_object(
      'reconciled', true,
      'duplicate', true,
      'charge', v_return.reverse_charge,
      'invoice_ref', v_return.charge_invoice_ref
    );
  end if;

  insert into public.seller_wallets(seller_id)
  values(v_return.seller_id)
  on conflict(seller_id) do nothing;

  select * into v_wallet
  from public.seller_wallets
  where seller_id = v_return.seller_id
  for update;

  update public.shiprocket_return_shipments
  set reverse_charge = round(p_actual_charge, 2),
      charge_invoice_ref = btrim(p_invoice_ref),
      charge_source = 'shiprocket_invoice_verified',
      charge_confirmed_at = now(),
      updated_at = now()
  where id = p_return_shipment_id;

  if round(p_actual_charge, 2) > 0 then
    insert into public.seller_wallet_transactions(
      seller_id, wallet_id, order_id, return_shipment_id,
      transaction_type, amount, description, reference_key
    ) values (
      v_return.seller_id, v_wallet.id, v_return.order_id, p_return_shipment_id,
      'debit', round(p_actual_charge, 2),
      'Shiprocket Return Shipping Charge',
      'shiprocket-return:' || p_return_shipment_id::text || ':actual-charge'
    )
    on conflict(reference_key) do nothing
    returning id into v_tx;

    if v_tx is not null then
      update public.seller_wallets
      set balance = balance - round(p_actual_charge, 2),
          updated_at = now()
      where id = v_wallet.id;
    end if;
  end if;

  return jsonb_build_object(
    'reconciled', true,
    'duplicate', false,
    'charge', round(p_actual_charge, 2),
    'seller_wallet_debited', round(p_actual_charge, 2),
    'wallet_balance', (select balance from public.seller_wallets where id = v_wallet.id),
    'invoice_ref', btrim(p_invoice_ref)
  );
end;
$$;

revoke all on function public.reconcile_shiprocket_return_charge(uuid, numeric, text) from public, anon, authenticated;
grant execute on function public.reconcile_shiprocket_return_charge(uuid, numeric, text) to service_role;

create table if not exists public.seller_wallets (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null unique references public.seller_profiles(id) on delete cascade,
  balance numeric(12,2) not null default 0,
  currency text not null default 'INR',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint seller_wallet_balance_finite check (balance > '-1000000000'::numeric and balance < '1000000000'::numeric)
);

create table if not exists public.seller_wallet_transactions (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.seller_profiles(id) on delete cascade,
  wallet_id uuid not null references public.seller_wallets(id) on delete cascade,
  shipment_id uuid references public.shiprocket_shipments(id) on delete set null,
  order_id uuid references public.orders(id) on delete set null,
  transaction_type text not null check (transaction_type in ('credit','debit','adjustment')),
  amount numeric(12,2) not null check (amount > 0),
  description text not null,
  reference_key text not null unique,
  created_at timestamptz not null default now()
);

alter table public.shiprocket_shipments
  add column if not exists delivery_charge numeric(12,2),
  add column if not exists settlement_status text not null default 'pending_delivery'
    check (settlement_status in ('pending_delivery','pending_charge','settled','failed')),
  add column if not exists delivered_at timestamptz,
  add column if not exists settlement_error text;

create index if not exists seller_wallet_transactions_seller_created_idx
  on public.seller_wallet_transactions(seller_id, created_at desc);
create index if not exists seller_wallet_transactions_order_idx
  on public.seller_wallet_transactions(order_id);

alter table public.seller_wallets enable row level security;
alter table public.seller_wallet_transactions enable row level security;

drop policy if exists "Sellers read own wallet" on public.seller_wallets;
create policy "Sellers read own wallet" on public.seller_wallets
  for select to authenticated
  using (exists (select 1 from public.seller_profiles sp where sp.id = seller_id and sp.user_id = (select auth.uid())));

drop policy if exists "Sellers read own wallet transactions" on public.seller_wallet_transactions;
create policy "Sellers read own wallet transactions" on public.seller_wallet_transactions
  for select to authenticated
  using (exists (select 1 from public.seller_profiles sp where sp.id = seller_id and sp.user_id = (select auth.uid())));

revoke insert, update, delete on public.seller_wallets from anon, authenticated;
revoke insert, update, delete on public.seller_wallet_transactions from anon, authenticated;
grant select on public.seller_wallets, public.seller_wallet_transactions to authenticated;

create or replace function public.settle_seller_wallet_for_shipment(p_shipment_id uuid, p_delivery_charge numeric)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_shipment public.shiprocket_shipments%rowtype;
  v_wallet public.seller_wallets%rowtype;
  v_sale numeric(12,2);
  v_charge numeric(12,2);
  v_credit_key text;
  v_debit_key text;
  v_credit_inserted boolean := false;
  v_debit_inserted boolean := false;
begin
  if coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role' then
    raise exception 'Service role required';
  end if;
  select * into v_shipment from public.shiprocket_shipments where id=p_shipment_id for update;
  if not found then raise exception 'Shipment not found'; end if;
  if lower(coalesce(v_shipment.current_status,'')) not in ('delivered','delivery completed','successfully delivered') then raise exception 'Shipment is not delivered'; end if;
  if v_shipment.seller_id is null then raise exception 'Shipment seller is missing'; end if;
  v_charge := coalesce(p_delivery_charge, v_shipment.delivery_charge);
  if v_charge is null or v_charge < 0 then
    update public.shiprocket_shipments set settlement_status='pending_charge',delivered_at=coalesce(delivered_at,now()),settlement_error='Waiting for actual Shiprocket delivery charge' where id=p_shipment_id;
    return jsonb_build_object('settled',false,'reason','delivery_charge_pending');
  end if;
  if v_shipment.settlement_status='settled' then return jsonb_build_object('settled',true,'duplicate',true); end if;
  select coalesce(sum(oi.quantity*oi.unit_price),0)::numeric(12,2) into v_sale
    from public.order_items oi where oi.order_id=v_shipment.order_id and oi.seller_id=v_shipment.seller_id;
  if v_sale <= 0 then raise exception 'No seller order item amount found'; end if;
  insert into public.seller_wallets(seller_id) values(v_shipment.seller_id) on conflict(seller_id) do nothing;
  select * into v_wallet from public.seller_wallets where seller_id=v_shipment.seller_id for update;
  v_credit_key := 'shipment:'||p_shipment_id::text||':sale-credit';
  v_debit_key := 'shipment:'||p_shipment_id::text||':shiprocket-debit';
  insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
    values(v_shipment.seller_id,v_wallet.id,p_shipment_id,v_shipment.order_id,'credit',v_sale,'Delivered product sale credit',v_credit_key)
    on conflict(reference_key) do nothing;
  v_credit_inserted := found;
  if v_charge > 0 then
    insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
      values(v_shipment.seller_id,v_wallet.id,p_shipment_id,v_shipment.order_id,'debit',v_charge,'Shiprocket delivery charge',v_debit_key)
      on conflict(reference_key) do nothing;
    v_debit_inserted := found;
  end if;
  update public.seller_wallets set balance=balance+(case when v_credit_inserted then v_sale else 0 end)-(case when v_debit_inserted then v_charge else 0 end),updated_at=now() where id=v_wallet.id;
  update public.shiprocket_shipments set delivery_charge=v_charge,settlement_status='settled',delivered_at=coalesce(delivered_at,now()),settlement_error=null,updated_at=now() where id=p_shipment_id;
  return jsonb_build_object('settled',true,'sale_credit',v_sale,'delivery_charge',v_charge,'net',v_sale-v_charge);
end;
$$;
revoke all on function public.settle_seller_wallet_for_shipment(uuid,numeric) from public,anon,authenticated;
grant execute on function public.settle_seller_wallet_for_shipment(uuid,numeric) to service_role;

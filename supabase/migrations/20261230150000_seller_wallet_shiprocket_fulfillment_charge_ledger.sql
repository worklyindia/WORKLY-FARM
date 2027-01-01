create table if not exists public.seller_fulfillment_charges (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.seller_profiles(id) on delete cascade,
  order_id uuid not null references public.orders(id) on delete cascade,
  shipment_id uuid references public.shiprocket_shipments(id) on delete set null,
  charge_type text not null check (charge_type in ('storage','pick_pack','fulfillment','dispatch','other')),
  amount numeric(12,2) not null check (amount > 0),
  currency text not null default 'INR' check (currency = 'INR'),
  provider text not null default 'shiprocket_fulfillment',
  provider_invoice_ref text not null,
  charge_status text not null default 'confirmed' check (charge_status in ('pending','confirmed','reversed')),
  raw_charge jsonb not null default '{}'::jsonb,
  charged_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique(provider, provider_invoice_ref, charge_type)
);
create index if not exists seller_fulfillment_charges_seller_order_idx on public.seller_fulfillment_charges(seller_id, order_id, charged_at desc);
alter table public.seller_fulfillment_charges enable row level security;
drop policy if exists "Sellers read own fulfillment charges" on public.seller_fulfillment_charges;
create policy "Sellers read own fulfillment charges" on public.seller_fulfillment_charges for select to authenticated using (seller_id in (select sp.id from public.seller_profiles sp where sp.user_id = auth.uid()));
drop policy if exists "Admins read fulfillment charges" on public.seller_fulfillment_charges;
create policy "Admins read fulfillment charges" on public.seller_fulfillment_charges for select to authenticated using (exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'::marketplace_role));
create or replace function public.apply_confirmed_seller_fulfillment_charge(p_seller_id uuid,p_order_id uuid,p_shipment_id uuid,p_charge_type text,p_amount numeric,p_provider_invoice_ref text,p_raw_charge jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path=public,auth as $$
declare v_charge_id uuid; v_wallet_id uuid; v_balance numeric;
begin
 if coalesce(auth.role(),'') <> 'service_role' then raise exception 'Service role required' using errcode='42501'; end if;
 if p_amount is null or p_amount <= 0 then raise exception 'A positive confirmed charge is required'; end if;
 if nullif(trim(p_provider_invoice_ref),'') is null then raise exception 'Provider invoice reference is required'; end if;
 if p_charge_type not in ('storage','pick_pack','fulfillment','dispatch','other') then raise exception 'Invalid fulfilment charge type'; end if;
 insert into public.seller_fulfillment_charges(seller_id,order_id,shipment_id,charge_type,amount,provider_invoice_ref,raw_charge)
 values(p_seller_id,p_order_id,p_shipment_id,p_charge_type,round(p_amount,2),trim(p_provider_invoice_ref),coalesce(p_raw_charge,'{}'::jsonb))
 on conflict(provider,provider_invoice_ref,charge_type) do nothing returning id into v_charge_id;
 if v_charge_id is null then
  select id into v_charge_id from public.seller_fulfillment_charges where provider='shiprocket_fulfillment' and provider_invoice_ref=trim(p_provider_invoice_ref) and charge_type=p_charge_type;
  return jsonb_build_object('applied',false,'duplicate',true,'charge_id',v_charge_id);
 end if;
 select id,balance into v_wallet_id,v_balance from public.seller_wallets where seller_id=p_seller_id for update;
 if v_wallet_id is null then
  insert into public.seller_wallets(seller_id,balance,hold_balance,currency) values(p_seller_id,0,0,'INR') returning id,balance into v_wallet_id,v_balance;
 end if;
 update public.seller_wallets set balance=round(balance-round(p_amount,2),2),updated_at=now() where id=v_wallet_id;
 insert into public.seller_wallet_transactions(seller_id,wallet_id,order_id,shipment_id,transaction_type,amount,description,reference_key)
 values(p_seller_id,v_wallet_id,p_order_id,p_shipment_id,'debit',round(p_amount,2),'Shiprocket Fulfilment '||initcap(replace(p_charge_type,'_',' '))||' Charge','shiprocket-fulfillment:'||v_charge_id::text);
 return jsonb_build_object('applied',true,'duplicate',false,'charge_id',v_charge_id,'debited_amount',round(p_amount,2));
end; $$;
revoke all on function public.apply_confirmed_seller_fulfillment_charge(uuid,uuid,uuid,text,numeric,text,jsonb) from public,anon,authenticated;
grant execute on function public.apply_confirmed_seller_fulfillment_charge(uuid,uuid,uuid,text,numeric,text,jsonb) to service_role;

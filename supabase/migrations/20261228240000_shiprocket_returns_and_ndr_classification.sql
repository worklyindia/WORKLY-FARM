alter table public.shiprocket_shipments
  add column if not exists ndr_classification text not null default 'unknown'
    check (ndr_classification in ('customer_fault_candidate','courier_fault_candidate','seller_fault_candidate','address_issue_candidate','unknown')),
  add column if not exists ndr_reason text,
  add column if not exists ndr_payload jsonb not null default '{}'::jsonb,
  add column if not exists ndr_review_status text not null default 'pending',
  add column if not exists ndr_last_synced_at timestamptz,
  add column if not exists ndr_buyer_response text,
  add column if not exists ndr_proof_reference text,
  add column if not exists ndr_evidence_source text;

create table if not exists public.shiprocket_returns (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  seller_id uuid not null references public.seller_profiles(id) on delete restrict,
  customer_id uuid not null references auth.users(id) on delete restrict,
  return_reference text not null unique,
  shiprocket_order_id text,
  shipment_id text,
  awb_code text,
  courier_name text,
  tracking_url text,
  label_url text,
  return_reason text not null,
  status text not null default 'creating',
  current_status text,
  etd timestamptz,
  raw_tracking jsonb not null default '{}'::jsonb,
  raw_response jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(order_id, seller_id)
);
create index if not exists shiprocket_returns_customer_idx on public.shiprocket_returns(customer_id, created_at desc);
create index if not exists shiprocket_returns_seller_idx on public.shiprocket_returns(seller_id, created_at desc);
alter table public.shiprocket_returns enable row level security;
drop policy if exists "Customers can view own Shiprocket returns" on public.shiprocket_returns;
create policy "Customers can view own Shiprocket returns" on public.shiprocket_returns
  for select to authenticated using (customer_id = auth.uid());
drop policy if exists "Sellers can view own Shiprocket returns" on public.shiprocket_returns;
create policy "Sellers can view own Shiprocket returns" on public.shiprocket_returns
  for select to authenticated using (exists (
    select 1 from public.seller_profiles sp where sp.id = seller_id and sp.user_id = auth.uid()
  ));

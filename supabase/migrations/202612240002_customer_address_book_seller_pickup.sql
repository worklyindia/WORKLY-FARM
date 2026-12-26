-- Customer address book and seller-specific Shiprocket pickup locations.
create table if not exists public.customer_addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  label text not null default 'Home',
  recipient_name text not null,
  phone text not null,
  address_line1 text not null,
  address_line2 text,
  landmark text,
  city text not null,
  district text,
  state text not null,
  pincode text not null check (pincode ~ '^[0-9]{6}$'),
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (length(regexp_replace(phone, '[^0-9]', '', 'g')) between 10 and 13)
);
create index if not exists customer_addresses_user_idx on public.customer_addresses(user_id, is_default desc, created_at desc);
alter table public.customer_addresses enable row level security;
drop policy if exists "Users manage own customer addresses" on public.customer_addresses;
create policy "Users manage own customer addresses" on public.customer_addresses
for all to authenticated using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);
grant select, insert, update, delete on public.customer_addresses to authenticated;

alter table public.seller_profiles
  add column if not exists pickup_contact_name text,
  add column if not exists pickup_phone text,
  add column if not exists pickup_email text,
  add column if not exists pickup_address_line1 text,
  add column if not exists pickup_address_line2 text,
  add column if not exists pickup_landmark text,
  add column if not exists pickup_city text,
  add column if not exists pickup_district text,
  add column if not exists pickup_state text,
  add column if not exists pickup_pincode text,
  add column if not exists shiprocket_pickup_location_name text,
  add column if not exists pickup_address_verified boolean not null default false;

-- A multi-seller order needs one shipment per seller parcel.
alter table public.shiprocket_shipments drop constraint if exists shiprocket_shipments_order_id_key;
alter table public.shiprocket_shipments add column if not exists seller_id uuid references public.seller_profiles(id) on delete restrict;
create unique index if not exists shiprocket_shipments_order_seller_uidx
  on public.shiprocket_shipments(order_id, seller_id) where seller_id is not null;
create index if not exists shiprocket_shipments_order_idx on public.shiprocket_shipments(order_id);

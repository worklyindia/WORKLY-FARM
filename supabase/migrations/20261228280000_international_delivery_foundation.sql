alter table public.customer_addresses
  add column if not exists country_name text not null default 'India',
  add column if not exists country_code text not null default 'IN',
  add column if not exists phone_country_code text not null default '91';

alter table public.seller_profiles
  add column if not exists pickup_country text not null default 'India',
  add column if not exists pickup_country_code text not null default 'IN';

alter table public.products
  add column if not exists hsn_code text,
  add column if not exists country_of_origin text not null default 'India',
  add column if not exists declared_value numeric;

alter table public.orders
  add column if not exists delivery_country_code text not null default 'IN';

alter table public.customer_addresses
  drop constraint if exists customer_addresses_country_code_check;
alter table public.customer_addresses
  add constraint customer_addresses_country_code_check
  check (country_code ~ '^[A-Z]{2}$');

alter table public.seller_profiles
  drop constraint if exists seller_profiles_pickup_country_code_check;
alter table public.seller_profiles
  add constraint seller_profiles_pickup_country_code_check
  check (pickup_country_code ~ '^[A-Z]{2}$');

create index if not exists customer_addresses_user_country_idx
  on public.customer_addresses(user_id, country_code);

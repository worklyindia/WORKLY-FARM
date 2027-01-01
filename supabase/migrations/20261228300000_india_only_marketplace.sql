alter table public.customer_addresses
  alter column country_name set default 'India',
  alter column country_code set default 'IN',
  alter column phone_country_code set default '91';
alter table public.customer_addresses
  add constraint customer_addresses_india_only_check
  check (country_code is null or country_code = 'IN');

alter table public.seller_profiles
  alter column pickup_country set default 'India',
  alter column pickup_country_code set default 'IN';
alter table public.seller_profiles
  add constraint seller_profiles_india_pickup_only_check
  check (pickup_country_code is null or pickup_country_code = 'IN');

alter table public.orders
  alter column delivery_country_code set default 'IN';
alter table public.orders
  add constraint orders_india_delivery_only_check
  check (delivery_country_code is null or delivery_country_code = 'IN');
alter table public.orders
  add constraint orders_india_delivery_address_only_check
  check (
    delivery_address is null
    or jsonb_typeof(delivery_address) <> 'object'
    or coalesce(delivery_address ->> 'country_code', 'IN') = 'IN'
  );

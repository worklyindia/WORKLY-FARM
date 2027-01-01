alter table public.products
  drop constraint if exists products_shipping_speed_preference_check;

alter table public.products
  alter column shipping_speed_preference set default 'standard';

update public.products
set shipping_speed_preference = case
  when shipping_speed_preference = 'fast' then 'express'
  when shipping_speed_preference = 'normal' then 'standard'
  else shipping_speed_preference
end;

alter table public.products
  add constraint products_shipping_speed_preference_check
  check (shipping_speed_preference in ('same_day', 'next_day', 'express', 'standard', 'economy'));

comment on column public.products.shipping_speed_preference is
  'Seller-selected delivery speed target. Eligible couriers must meet the ETA tier for the destination PIN code; economy chooses the lowest available rate.';

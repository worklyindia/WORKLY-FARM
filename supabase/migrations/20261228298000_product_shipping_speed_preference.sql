alter table public.products
  add column if not exists shipping_speed_preference text not null default 'normal';

alter table public.products
  drop constraint if exists products_shipping_speed_preference_check;

alter table public.products
  add constraint products_shipping_speed_preference_check
  check (shipping_speed_preference in ('fast', 'normal'));

comment on column public.products.shipping_speed_preference is
  'Seller preference for courier selection: fast prefers shortest available delivery estimate; normal prefers lowest available rate.';

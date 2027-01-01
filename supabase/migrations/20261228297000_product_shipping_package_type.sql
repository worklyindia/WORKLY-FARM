alter table public.products
  add column if not exists shipping_package_type text not null default 'separate_packages';

alter table public.products
  drop constraint if exists products_shipping_package_type_check;

alter table public.products
  add constraint products_shipping_package_type_check
  check (shipping_package_type in ('single_package', 'separate_packages'));

comment on column public.products.shipping_package_type is
  'Seller-selected fulfilment rule: one combined parcel for the ordered quantity, or one parcel per unit.';

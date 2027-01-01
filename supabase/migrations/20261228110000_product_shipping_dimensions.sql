alter table public.products
  add column if not exists shipping_weight_kg numeric(10,3),
  add column if not exists shipping_length_cm numeric(10,2),
  add column if not exists shipping_breadth_cm numeric(10,2),
  add column if not exists shipping_height_cm numeric(10,2);

alter table public.products
  drop constraint if exists products_shipping_dimensions_valid;

alter table public.products
  add constraint products_shipping_dimensions_valid
  check (
    (shipping_weight_kg is null or shipping_weight_kg > 0)
    and (shipping_length_cm is null or shipping_length_cm > 0)
    and (shipping_breadth_cm is null or shipping_breadth_cm > 0)
    and (shipping_height_cm is null or shipping_height_cm > 0)
  );

comment on column public.products.shipping_weight_kg is 'Seller-entered packed shipping weight per product unit in kilograms.';
comment on column public.products.shipping_length_cm is 'Seller-entered packed parcel length per product unit in centimetres.';
comment on column public.products.shipping_breadth_cm is 'Seller-entered packed parcel breadth per product unit in centimetres.';
comment on column public.products.shipping_height_cm is 'Seller-entered packed parcel height per product unit in centimetres.';

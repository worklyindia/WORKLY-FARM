alter table public.shiprocket_shipments
  add column if not exists order_item_id uuid references public.order_items(id) on delete set null,
  add column if not exists unit_index integer,
  add column if not exists parcel_label text;

alter table public.shiprocket_shipments
  drop constraint if exists shiprocket_shipments_unit_index_check;

alter table public.shiprocket_shipments
  add constraint shiprocket_shipments_unit_index_check
  check (unit_index is null or unit_index > 0);

drop index if exists public.shiprocket_shipments_order_seller_uidx;

create unique index if not exists shiprocket_shipments_order_seller_item_unit_uidx
  on public.shiprocket_shipments(order_id, seller_id, order_item_id, unit_index);

create index if not exists shiprocket_shipments_order_item_idx
  on public.shiprocket_shipments(order_item_id);

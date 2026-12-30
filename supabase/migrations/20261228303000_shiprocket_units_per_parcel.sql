alter table public.shiprocket_shipments
  add column units_per_parcel integer not null default 1;
alter table public.shiprocket_shipments
  add constraint shiprocket_shipments_units_per_parcel_check
  check (units_per_parcel > 0);

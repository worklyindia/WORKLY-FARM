alter table public.shiprocket_shipments
  add column pickup_status text not null default 'pending',
  add column pickup_requested_at timestamptz,
  add column pickup_request_id text,
  add column pickup_error text;

alter table public.shiprocket_shipments
  add constraint shiprocket_shipments_pickup_status_check
  check (pickup_status in ('pending', 'scheduled', 'failed'));

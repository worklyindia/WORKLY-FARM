-- Shiprocket shipment metadata and webhook event history.
create table if not exists public.shiprocket_shipments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete cascade,
  provider text not null default 'shiprocket' check (provider = 'shiprocket'),
  shiprocket_order_id text,
  shipment_id text,
  awb_code text unique,
  courier_name text,
  tracking_url text,
  current_status text not null default 'not_created',
  current_status_id integer,
  etd timestamptz,
  label_url text,
  manifest_url text,
  raw_tracking jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists shiprocket_shipments_awb_idx on public.shiprocket_shipments(awb_code);
alter table public.shiprocket_shipments enable row level security;
create policy "Customers and admins read Shiprocket shipment"
on public.shiprocket_shipments for select to authenticated
using (
  exists (select 1 from public.orders o where o.id = order_id and o.customer_id = (select auth.uid()))
  or exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin')
);
grant select on public.shiprocket_shipments to authenticated;

create table if not exists public.shiprocket_tracking_events (
  id bigint generated always as identity primary key,
  shipment_id uuid not null references public.shiprocket_shipments(id) on delete cascade,
  awb_code text not null,
  status text not null,
  status_id integer,
  event_time timestamptz,
  location text,
  remarks text,
  payload jsonb not null default '{}'::jsonb,
  received_at timestamptz not null default now(),
  unique (awb_code, status, event_time, location)
);
create index if not exists shiprocket_tracking_events_shipment_idx
  on public.shiprocket_tracking_events(shipment_id, event_time desc);
alter table public.shiprocket_tracking_events enable row level security;
create policy "Customers and admins read Shiprocket tracking events"
on public.shiprocket_tracking_events for select to authenticated
using (
  exists (
    select 1 from public.shiprocket_shipments s
    join public.orders o on o.id = s.order_id
    where s.id = public.shiprocket_tracking_events.shipment_id and o.customer_id = (select auth.uid())
  )
  or exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin')
);
grant select on public.shiprocket_tracking_events to authenticated;

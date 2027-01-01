create extension if not exists pgcrypto;
create table if not exists public.shiprocket_webhook_events (
 id uuid primary key default gen_random_uuid(),
 event_fingerprint text not null unique,
 event_type text not null default 'unknown',
 event_status text not null default 'received' check (event_status in ('received','processed','failed','duplicate')),
 awb_code text,
 shipment_id uuid references public.shiprocket_shipments(id) on delete set null,
 return_id uuid references public.shiprocket_returns(id) on delete set null,
 order_id uuid,
 status_text text,
 event_time timestamptz,
 received_at timestamptz not null default now(),
 processed_at timestamptz,
 matched boolean,
 error_message text,
 payload jsonb not null default '{}'::jsonb,
 source text not null default 'shiprocket_webhook'
);
create index if not exists shiprocket_webhook_events_received_idx on public.shiprocket_webhook_events(received_at desc);
create index if not exists shiprocket_webhook_events_awb_idx on public.shiprocket_webhook_events(awb_code);
create index if not exists shiprocket_webhook_events_status_idx on public.shiprocket_webhook_events(event_status);
alter table public.shiprocket_webhook_events enable row level security;
revoke all on public.shiprocket_webhook_events from anon, authenticated;
grant select on public.shiprocket_webhook_events to authenticated;
drop policy if exists "Admins can read Shiprocket webhook events" on public.shiprocket_webhook_events;
create policy "Admins can read Shiprocket webhook events" on public.shiprocket_webhook_events for select to authenticated using (exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));

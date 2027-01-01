alter table public.shiprocket_webhook_events add column if not exists retry_count integer not null default 0;
create index if not exists shiprocket_webhook_events_failed_idx on public.shiprocket_webhook_events(event_status,received_at desc);

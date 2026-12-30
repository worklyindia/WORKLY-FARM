alter table public.shiprocket_webhook_events add column if not exists duplicate_count integer not null default 0;
alter table public.shiprocket_webhook_events add column if not exists last_received_at timestamptz not null default now();

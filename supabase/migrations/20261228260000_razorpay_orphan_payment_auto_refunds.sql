create table if not exists public.razorpay_orphan_payment_refunds (
 id uuid primary key default gen_random_uuid(),
 provider_order_id text not null,
 provider_payment_id text not null unique,
 workly_order_id uuid,
 amount numeric(12,2) not null check(amount>0),
 currency text not null check(currency='INR'),
 status text not null default 'pending' check(status in ('pending','refund_pending','processed','failed','needs_review')),
 provider_refund_id text unique,
 failure_message text,
 webhook_event_id text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
alter table public.razorpay_orphan_payment_refunds enable row level security;
revoke all on public.razorpay_orphan_payment_refunds from public,anon,authenticated;
grant select,insert,update on public.razorpay_orphan_payment_refunds to service_role;
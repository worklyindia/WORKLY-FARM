-- Admin-visible nightly Razorpay test-mode reconciliation reports.
create table if not exists public.razorpay_reconciliation_runs (
  id uuid primary key default gen_random_uuid(),
  mode text not null check (mode in ('test')),
  started_at timestamptz not null default now(),
  completed_at timestamptz,
  checked_count integer not null default 0,
  mismatch_count integer not null default 0,
  status text not null default 'running',
  error_message text
);

create table if not exists public.razorpay_reconciliation_items (
  id uuid primary key default gen_random_uuid(),
  run_id uuid not null references public.razorpay_reconciliation_runs(id) on delete cascade,
  order_id uuid references public.orders(id) on delete set null,
  provider_order_id text,
  provider_payment_id text,
  mismatch_type text not null,
  local_amount_paise bigint,
  provider_amount_paise bigint,
  local_payment_status text,
  provider_order_status text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists razorpay_reconciliation_runs_started_idx
  on public.razorpay_reconciliation_runs(started_at desc);
create index if not exists razorpay_reconciliation_items_run_idx
  on public.razorpay_reconciliation_items(run_id, created_at desc);
create index if not exists razorpay_reconciliation_items_order_idx
  on public.razorpay_reconciliation_items(order_id, created_at desc);

alter table public.razorpay_reconciliation_runs enable row level security;
alter table public.razorpay_reconciliation_items enable row level security;
revoke all on public.razorpay_reconciliation_runs from anon, authenticated;
revoke all on public.razorpay_reconciliation_items from anon, authenticated;
grant select on public.razorpay_reconciliation_runs to authenticated;
grant select on public.razorpay_reconciliation_items to authenticated;
grant all on public.razorpay_reconciliation_runs to service_role;
grant all on public.razorpay_reconciliation_items to service_role;

drop policy if exists "Admins read Razorpay reconciliation runs" on public.razorpay_reconciliation_runs;
create policy "Admins read Razorpay reconciliation runs"
on public.razorpay_reconciliation_runs for select to authenticated
using (exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));

drop policy if exists "Admins read Razorpay reconciliation items" on public.razorpay_reconciliation_items;
create policy "Admins read Razorpay reconciliation items"
on public.razorpay_reconciliation_items for select to authenticated
using (exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));

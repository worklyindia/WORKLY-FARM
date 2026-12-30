create table if not exists public.customer_support_requests (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references auth.users(id) on delete cascade,
  order_id uuid null references public.orders(id) on delete set null,
  category text not null check (category in ('order','payment','delivery','cancellation','return_refund','account_privacy','seller_complaint','other')),
  subject text not null check (char_length(btrim(subject)) between 4 and 140),
  description text not null check (char_length(btrim(description)) between 10 and 5000),
  status text not null default 'open' check (status in ('open','in_progress','waiting_customer','resolved','closed')),
  admin_response text null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  resolved_at timestamptz null
);
create index if not exists customer_support_requests_customer_created_idx on public.customer_support_requests(customer_id, created_at desc);
create index if not exists customer_support_requests_status_created_idx on public.customer_support_requests(status, created_at desc);
alter table public.customer_support_requests enable row level security;
drop policy if exists customer_support_requests_read_own_or_admin on public.customer_support_requests;
create policy customer_support_requests_read_own_or_admin on public.customer_support_requests for select to authenticated using (
  customer_id = auth.uid() or exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin')
);
drop policy if exists customer_support_requests_insert_own on public.customer_support_requests;
create policy customer_support_requests_insert_own on public.customer_support_requests for insert to authenticated with check (
  customer_id = auth.uid() and status = 'open' and admin_response is null and resolved_at is null
);
drop policy if exists customer_support_requests_admin_update on public.customer_support_requests;
create policy customer_support_requests_admin_update on public.customer_support_requests for update to authenticated using (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin')
) with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin'));
revoke all on public.customer_support_requests from anon;
grant select, insert, update on public.customer_support_requests to authenticated;

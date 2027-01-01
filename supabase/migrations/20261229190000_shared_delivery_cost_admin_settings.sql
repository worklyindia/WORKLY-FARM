create table if not exists public.shared_delivery_cost_settings (
  id smallint primary key default 1 check (id=1),
  customer_percent numeric(5,2) not null default 25 check (customer_percent between 0 and 100),
  seller_percent numeric(5,2) not null default 50 check (seller_percent between 0 and 100),
  workly_mart_percent numeric(5,2) not null default 25 check (workly_mart_percent between 0 and 100),
  is_enabled boolean not null default true,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);
insert into public.shared_delivery_cost_settings(id) values(1) on conflict(id) do nothing;
alter table public.shared_delivery_cost_settings enable row level security;
drop policy if exists "Admins read shared delivery cost settings" on public.shared_delivery_cost_settings;
drop policy if exists "Admins update shared delivery cost settings" on public.shared_delivery_cost_settings;
drop policy if exists "Admins insert shared delivery cost settings" on public.shared_delivery_cost_settings;
create policy "Admins read shared delivery cost settings" on public.shared_delivery_cost_settings for select to authenticated using (private.is_admin_user());
create policy "Admins update shared delivery cost settings" on public.shared_delivery_cost_settings for update to authenticated using (private.is_admin_user()) with check (private.is_admin_user());
create policy "Admins insert shared delivery cost settings" on public.shared_delivery_cost_settings for insert to authenticated with check (private.is_admin_user());
grant select,insert,update on public.shared_delivery_cost_settings to authenticated,service_role;
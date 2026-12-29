create table if not exists public.refund_product_settings (
  id integer primary key default 1 check (id = 1),
  customer_changed_mind_pays_reverse_pickup boolean not null default true,
  seller_fault_pays_reverse_pickup boolean not null default true,
  workly_pays_reverse_pickup boolean not null default false,
  refund_original_delivery_on_seller_fault boolean not null default true,
  refund_original_delivery_on_customer_change_mind boolean not null default false,
  deduct_only_verified_actual_reverse_charge boolean not null default true,
  is_enabled boolean not null default true,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);

insert into public.refund_product_settings (id)
values (1)
on conflict (id) do nothing;

alter table public.refund_product_settings enable row level security;

drop policy if exists refund_product_settings_admin_read on public.refund_product_settings;
create policy refund_product_settings_admin_read
on public.refund_product_settings for select to authenticated
using (private.is_admin_user());

drop policy if exists refund_product_settings_admin_update on public.refund_product_settings;
create policy refund_product_settings_admin_update
on public.refund_product_settings for update to authenticated
using (private.is_admin_user())
with check (private.is_admin_user());

drop policy if exists refund_product_settings_admin_insert on public.refund_product_settings;
create policy refund_product_settings_admin_insert
on public.refund_product_settings for insert to authenticated
with check (private.is_admin_user());

grant select, insert, update on public.refund_product_settings to authenticated;

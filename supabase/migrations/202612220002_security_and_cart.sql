-- Security and marketplace workflow hardening.
-- Apply after 202612220001_initial_marketplace.sql.

-- Create a profile for every new Auth user. The role always defaults to customer;
-- never trust user-editable auth metadata to assign privileged roles.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', ''))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- Prevent customers from promoting themselves or changing their role.
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (full_name, phone, updated_at) on public.profiles to authenticated;

drop policy if exists "Users read own profile" on public.profiles;
drop policy if exists "Users update own profile" on public.profiles;
create policy "Read own profile" on public.profiles
  for select to authenticated using ((select auth.uid()) = id);
create policy "Update own safe profile fields" on public.profiles
  for update to authenticated using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- Public visitors see only approved stores; sellers see their own store.
drop policy if exists "Sellers read own store" on public.seller_profiles;
create policy "Read approved stores or own store" on public.seller_profiles
  for select to anon, authenticated
  using (
    verification_status = 'approved'
    or user_id = (select auth.uid())
  );

-- Sellers can create one store for their own account. Approval is admin-only.
drop policy if exists "Sellers create own store" on public.seller_profiles;
create policy "Create own seller store" on public.seller_profiles
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and verification_status = 'pending'
  );

revoke all on public.seller_profiles from anon, authenticated;
grant select on public.seller_profiles to anon, authenticated;
grant insert (user_id, store_name, owner_name, state, district, address)
  on public.seller_profiles to authenticated;

-- Products: public reads active listings; sellers read/manage only their own.
drop policy if exists "Anyone can read active products" on public.products;
drop policy if exists "Sellers create own products" on public.products;
drop policy if exists "Sellers update own products" on public.products;
create policy "Read active or own products" on public.products
  for select to anon, authenticated
  using (
    status = 'active'
    or seller_id in (
      select id from public.seller_profiles where user_id = (select auth.uid())
    )
  );
create policy "Approved sellers create pending products" on public.products
  for insert to authenticated
  with check (
    status = 'pending_review'
    and seller_id in (
      select id from public.seller_profiles
      where user_id = (select auth.uid()) and verification_status = 'approved'
    )
  );
create policy "Sellers update own products" on public.products
  for update to authenticated
  using (
    seller_id in (select id from public.seller_profiles where user_id = (select auth.uid()))
  )
  with check (
    seller_id in (select id from public.seller_profiles where user_id = (select auth.uid()))
  );
create policy "Sellers delete own draft or rejected products" on public.products
  for delete to authenticated
  using (
    status in ('draft', 'rejected')
    and seller_id in (select id from public.seller_profiles where user_id = (select auth.uid()))
  );

-- Do not allow clients to set moderation status or seller ownership on insert.
revoke all on public.products from anon, authenticated;
grant select on public.products to anon, authenticated;
grant insert (seller_id, category_id, name, description, price, unit, available_quantity, state, district, image_paths)
  on public.products to authenticated;
grant update (category_id, name, description, price, unit, available_quantity, state, district, image_paths, updated_at)
  on public.products to authenticated;
grant delete on public.products to authenticated;

-- Basic customer cart.
create table if not exists public.cart_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  quantity numeric(12,3) not null check (quantity > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, product_id)
);
alter table public.cart_items enable row level security;
revoke all on public.cart_items from anon, authenticated;
grant select, insert, update, delete on public.cart_items to authenticated;
create policy "Customers manage own cart" on public.cart_items
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- Indexes for catalogue, seller lookup and customer order history.
create index if not exists products_status_created_idx on public.products(status, created_at desc);
create index if not exists products_category_status_idx on public.products(category_id, status);
create index if not exists products_seller_idx on public.products(seller_id);
create index if not exists seller_profiles_user_idx on public.seller_profiles(user_id);
create index if not exists orders_customer_created_idx on public.orders(customer_id, created_at desc);
create index if not exists order_items_seller_idx on public.order_items(seller_id);
create index if not exists cart_items_user_idx on public.cart_items(user_id);

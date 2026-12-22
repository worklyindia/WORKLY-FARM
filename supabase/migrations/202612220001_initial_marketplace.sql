-- Workly Farm initial schema. Apply with Supabase CLI or SQL Editor.
create extension if not exists pgcrypto;

create type public.marketplace_role as enum ('customer', 'seller', 'admin');
create type public.product_status as enum ('draft', 'pending_review', 'active', 'rejected', 'archived');
create type public.order_status as enum ('pending', 'confirmed', 'packed', 'shipped', 'delivered', 'cancelled');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  phone text unique,
  role public.marketplace_role not null default 'customer',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.seller_profiles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  store_name text not null,
  owner_name text not null,
  state text,
  district text,
  address text,
  verification_status text not null default 'pending' check (verification_status in ('pending','approved','rejected')),
  created_at timestamptz not null default now()
);

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  slug text not null unique,
  is_active boolean not null default true,
  sort_order int not null default 0
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.seller_profiles(id) on delete restrict,
  category_id uuid references public.categories(id) on delete set null,
  name text not null,
  description text,
  price numeric(12,2) not null check (price >= 0),
  unit text not null default 'kg',
  available_quantity numeric(12,3) not null default 0 check (available_quantity >= 0),
  state text,
  district text,
  image_paths text[] not null default '{}',
  status public.product_status not null default 'pending_review',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.orders (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id) on delete restrict,
  status public.order_status not null default 'pending',
  subtotal numeric(12,2) not null check (subtotal >= 0),
  delivery_address jsonb not null,
  payment_method text not null default 'cod',
  payment_status text not null default 'pending',
  created_at timestamptz not null default now()
);

create table public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete restrict,
  seller_id uuid not null references public.seller_profiles(id) on delete restrict,
  quantity numeric(12,3) not null check (quantity > 0),
  unit_price numeric(12,2) not null check (unit_price >= 0)
);

alter table public.profiles enable row level security;
alter table public.seller_profiles enable row level security;
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;

create policy "Users read own profile" on public.profiles for select to authenticated using (id = auth.uid());
create policy "Users update own profile" on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
create policy "Anyone can read active categories" on public.categories for select using (is_active = true);
create policy "Anyone can read active products" on public.products for select using (status = 'active');
create policy "Sellers read own store" on public.seller_profiles for select to authenticated using (user_id = auth.uid());
create policy "Sellers create own store" on public.seller_profiles for insert to authenticated with check (user_id = auth.uid());
create policy "Sellers update own products" on public.products for update to authenticated
  using (seller_id in (select id from public.seller_profiles where user_id = auth.uid()))
  with check (seller_id in (select id from public.seller_profiles where user_id = auth.uid()));
create policy "Sellers create own products" on public.products for insert to authenticated
  with check (seller_id in (select id from public.seller_profiles where user_id = auth.uid()));
create policy "Customers read own orders" on public.orders for select to authenticated using (customer_id = auth.uid());
create policy "Customers create own orders" on public.orders for insert to authenticated with check (customer_id = auth.uid());
create policy "Customers read own order items" on public.order_items for select to authenticated
  using (order_id in (select id from public.orders where customer_id = auth.uid()));

insert into public.categories (name, slug, sort_order) values
 ('Grains','grains',1), ('Pulses','pulses',2), ('Fruits','fruits',3),
 ('Vegetables','vegetables',4), ('Oilseeds','oilseeds',5), ('Spices','spices',6),
 ('Seeds','seeds',7), ('Farm Supplies','farm-supplies',8)
on conflict (slug) do nothing;

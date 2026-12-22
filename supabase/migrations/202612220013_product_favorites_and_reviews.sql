-- Product favourites and buyer reviews for the marketplace.
create table if not exists public.product_favorites (
  user_id uuid not null references public.profiles(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, product_id)
);
alter table public.product_favorites enable row level security;
drop policy if exists "Users read own product favorites" on public.product_favorites;
create policy "Users read own product favorites" on public.product_favorites for select to authenticated using (user_id = auth.uid());
drop policy if exists "Users add own product favorites" on public.product_favorites;
create policy "Users add own product favorites" on public.product_favorites for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "Users remove own product favorites" on public.product_favorites;
create policy "Users remove own product favorites" on public.product_favorites for delete to authenticated using (user_id = auth.uid());

create table if not exists public.product_reviews (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  customer_id uuid not null references public.profiles(id) on delete cascade,
  rating smallint not null check (rating between 1 and 5),
  review_text text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (product_id, customer_id)
);
create index if not exists product_reviews_product_created_idx on public.product_reviews(product_id, created_at desc);
alter table public.product_reviews enable row level security;
drop policy if exists "Product reviews are publicly readable" on public.product_reviews;
create policy "Product reviews are publicly readable" on public.product_reviews for select to anon, authenticated using (true);
drop policy if exists "Verified buyers can review products" on public.product_reviews;
create policy "Verified buyers can review products" on public.product_reviews for insert to authenticated with check (
  customer_id = auth.uid() and exists (
    select 1 from public.order_items oi join public.orders o on o.id = oi.order_id
    where oi.product_id = product_reviews.product_id and o.customer_id = auth.uid()
  )
);
drop policy if exists "Customers update their own product reviews" on public.product_reviews;
create policy "Customers update their own product reviews" on public.product_reviews for update to authenticated
using (customer_id = auth.uid()) with check (
  customer_id = auth.uid() and exists (
    select 1 from public.order_items oi join public.orders o on o.id = oi.order_id
    where oi.product_id = product_reviews.product_id and o.customer_id = auth.uid()
  )
);
drop policy if exists "Customers delete their own product reviews" on public.product_reviews;
create policy "Customers delete their own product reviews" on public.product_reviews for delete to authenticated using (customer_id = auth.uid());
grant select, insert, update, delete on public.product_reviews to anon, authenticated;
grant select, insert, delete on public.product_favorites to authenticated;
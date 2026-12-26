-- Seller dashboard management permissions.
-- Sellers may edit only their own store profile and manage their own products.
grant update on public.seller_profiles to authenticated;
grant update, delete on public.products to authenticated;

drop policy if exists "Sellers update own store profile" on public.seller_profiles;
create policy "Sellers update own store profile"
on public.seller_profiles
for update
to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

drop policy if exists "Sellers delete own products without order history" on public.products;
create policy "Sellers delete own products without order history"
on public.products
for delete
to authenticated
using (
  seller_id in (
    select sp.id from public.seller_profiles sp
    where sp.user_id = (select auth.uid())
  )
  and not exists (
    select 1 from public.order_items oi
    where oi.product_id = products.id
  )
);

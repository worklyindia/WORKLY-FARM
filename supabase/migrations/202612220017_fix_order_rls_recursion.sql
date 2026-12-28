-- Break the orders <-> order_items RLS cycle without broadening user access.
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

create or replace function private.is_workly_admin()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.role = 'admin'::public.marketplace_role
  );
$$;

create or replace function private.is_seller_for_order(p_order_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.order_items oi
    join public.seller_profiles sp on sp.id = oi.seller_id
    where oi.order_id = p_order_id and sp.user_id = (select auth.uid())
  );
$$;

create or replace function private.owns_order(p_order_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.orders o
    where o.id = p_order_id and o.customer_id = (select auth.uid())
  );
$$;

create or replace function private.purchased_product(p_product_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.order_items oi
    join public.orders o on o.id = oi.order_id
    where oi.product_id = p_product_id and o.customer_id = (select auth.uid())
  );
$$;

create or replace function private.can_read_order_item(p_order_id uuid,p_seller_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select private.is_workly_admin()
    or private.owns_order(p_order_id)
    or exists (
      select 1 from public.seller_profiles sp
      where sp.id = p_seller_id and sp.user_id = (select auth.uid())
    );
$$;

revoke all on function private.is_workly_admin() from public, anon;
revoke all on function private.is_seller_for_order(uuid) from public, anon;
revoke all on function private.owns_order(uuid) from public, anon;
revoke all on function private.purchased_product(uuid) from public, anon;
revoke all on function private.can_read_order_item(uuid,uuid) from public, anon;
grant execute on function private.is_workly_admin() to authenticated;
grant execute on function private.is_seller_for_order(uuid) to authenticated;
grant execute on function private.owns_order(uuid) to authenticated;
grant execute on function private.purchased_product(uuid) to authenticated;
grant execute on function private.can_read_order_item(uuid,uuid) to authenticated;

drop policy if exists "Admins read all order items" on public.order_items;
drop policy if exists "Customers read own order items" on public.order_items;
drop policy if exists "Sellers and customers read relevant order items" on public.order_items;
create policy "Participants read relevant order items"
on public.order_items for select to authenticated
using (private.can_read_order_item(order_id,seller_id));

drop policy if exists "Admins read all orders" on public.orders;
drop policy if exists "Customers read own orders" on public.orders;
drop policy if exists "Sellers read orders containing their items" on public.orders;
create policy "Customers sellers and admins read relevant orders"
on public.orders for select to authenticated
using (
  customer_id = (select auth.uid())
  or private.is_workly_admin()
  or private.is_seller_for_order(id)
);

drop policy if exists "Verified buyers can review products" on public.product_reviews;
create policy "Verified buyers can review products"
on public.product_reviews for insert to authenticated
with check (
  customer_id = (select auth.uid())
  and private.purchased_product(product_id)
);

drop policy if exists "Customers update their own product reviews" on public.product_reviews;
create policy "Customers update their own product reviews"
on public.product_reviews for update to authenticated
using (customer_id = (select auth.uid()))
with check (
  customer_id = (select auth.uid())
  and private.purchased_product(product_id)
);

-- Categories: keep anonymous active-category browsing, combine authenticated reads with admin access.
drop policy if exists "Admins manage categories" on public.categories;
drop policy if exists "Anyone can read active categories" on public.categories;
create policy "Anyone can read active categories"
on public.categories for select to anon using (is_active = true);
create policy "Authenticated read active categories or admin"
on public.categories for select to authenticated
using (is_active = true or private.is_admin_user());
create policy "Admins create categories"
on public.categories for insert to authenticated
with check (private.is_admin_user());
create policy "Admins update categories"
on public.categories for update to authenticated
using (private.is_admin_user()) with check (private.is_admin_user());
create policy "Admins delete categories"
on public.categories for delete to authenticated
using (private.is_admin_user());

-- Products: preserve the country/ownership filter for public customers and add admin visibility to the authenticated policy.
drop policy if exists "Admins read all products" on public.products;
drop policy if exists "Read products in customer's delivery country or own" on public.products;
create policy "Read products in customer's delivery country or own"
on public.products for select to anon
using (
  status = 'active'::product_status
  and exists (
    select 1 from public.seller_profiles sp
    where sp.id = products.seller_id
      and upper(coalesce(nullif(btrim(sp.pickup_country_code),''),'IN')) =
        coalesce((select nullif(upper(btrim(ca.country_code)),'')
          from public.customer_addresses ca
          where ca.user_id=(select auth.uid())
          order by ca.is_default desc,ca.created_at desc limit 1),'IN')
  )
  or seller_id in (select sp.id from public.seller_profiles sp where sp.user_id=(select auth.uid()))
);
create policy "Authenticated read country products own or admin"
on public.products for select to authenticated
using (
  (
    status = 'active'::product_status
    and exists (
      select 1 from public.seller_profiles sp
      where sp.id = products.seller_id
        and upper(coalesce(nullif(btrim(sp.pickup_country_code),''),'IN')) =
          coalesce((select nullif(upper(btrim(ca.country_code)),'')
            from public.customer_addresses ca
            where ca.user_id=(select auth.uid())
            order by ca.is_default desc,ca.created_at desc limit 1),'IN')
    )
  )
  or seller_id in (select sp.id from public.seller_profiles sp where sp.user_id=(select auth.uid()))
  or private.is_admin_user()
);

-- Seller profiles: public users see approved or own stores; admins also see all applications.
drop policy if exists "Admins read all seller applications" on public.seller_profiles;
drop policy if exists "Read approved stores or own store" on public.seller_profiles;
create policy "Read approved stores or own store"
on public.seller_profiles for select to anon
using (verification_status='approved' or user_id=(select auth.uid()));
create policy "Authenticated read approved stores own or admin"
on public.seller_profiles for select to authenticated
using (verification_status='approved' or user_id=(select auth.uid()) or private.is_admin_user());

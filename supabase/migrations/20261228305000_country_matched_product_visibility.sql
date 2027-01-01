drop policy if exists "Read active or own products" on public.products;
create policy "Read products in customer's delivery country or own"
on public.products
for select
to anon, authenticated
using (
  (
    status = 'active'
    and exists (
      select 1
      from public.seller_profiles sp
      where sp.id = products.seller_id
        and upper(coalesce(nullif(btrim(sp.pickup_country_code), ''), 'IN')) =
          coalesce((
            select nullif(upper(btrim(ca.country_code)), '')
            from public.customer_addresses ca
            where ca.user_id = (select auth.uid())
            order by ca.is_default desc, ca.created_at desc
            limit 1
          ), 'IN')
    )
  )
  or seller_id in (
    select sp.id from public.seller_profiles sp
    where sp.user_id = (select auth.uid())
  )
);

drop policy if exists "Admins create products" on public.products;
create policy "Admins create products"
on public.products
for insert
to authenticated
with check (
  exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.role = 'admin'::marketplace_role
  )
);
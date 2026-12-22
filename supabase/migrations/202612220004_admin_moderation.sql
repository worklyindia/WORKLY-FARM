-- Admin moderation. Promote trusted admin accounts manually in Supabase SQL Editor.
-- No client-side role promotion is granted.
create policy "Admins read all seller applications" on public.seller_profiles
  for select to authenticated
  using (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'));
create policy "Admins moderate seller applications" on public.seller_profiles
  for update to authenticated
  using (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'))
  with check (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'));
grant update (verification_status) on public.seller_profiles to authenticated;

create policy "Admins read all products" on public.products
  for select to authenticated
  using (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'));
create policy "Admins moderate products" on public.products
  for update to authenticated
  using (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'))
  with check (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'));
grant update (status) on public.products to authenticated;

create policy "Admins read profiles" on public.profiles
  for select to authenticated
  using (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'));

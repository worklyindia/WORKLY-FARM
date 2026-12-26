-- Fix the profiles self-reference that raised Postgres 42P17 across wishlist,
-- seller and delivery account screens. Keep RLS enabled and preserve own-row access.
drop policy if exists "Admins read profiles" on public.profiles;

-- Only the verified owner account is promoted. The role column remains unavailable
-- for client updates (see 202612220002_security_and_cart.sql).
update public.profiles p
set role = case when exists (
  select 1 from auth.users u
  where u.id = p.id and lower(u.email) = lower('gohilvishal7600@gmail.com')
) then 'admin'::public.marketplace_role else 'customer'::public.marketplace_role end,
updated_at = now()
where p.role <> case when exists (
  select 1 from auth.users u
  where u.id = p.id and lower(u.email) = lower('gohilvishal7600@gmail.com')
) then 'admin'::public.marketplace_role else 'customer'::public.marketplace_role end;

revoke update (role) on public.profiles from anon, authenticated;

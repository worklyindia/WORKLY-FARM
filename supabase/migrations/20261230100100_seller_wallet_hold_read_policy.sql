alter table public.seller_wallet_holds enable row level security;
drop policy if exists "Sellers read own wallet holds" on public.seller_wallet_holds;
create policy "Sellers read own wallet holds" on public.seller_wallet_holds
  for select to authenticated
  using (exists (
    select 1 from public.seller_profiles sp
    where sp.id=seller_wallet_holds.seller_id
      and sp.user_id=(select auth.uid())
  ));
grant select on public.seller_wallet_holds to authenticated;

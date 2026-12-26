-- Seller lifecycle, store/category branding and admin catalogue controls.
alter table public.seller_profiles
  add column if not exists logo_url text,
  add column if not exists is_suspended boolean not null default false,
  add column if not exists suspended_at timestamptz,
  add column if not exists reapply_after timestamptz;

alter table public.categories
  add column if not exists image_url text;

grant insert, update, delete on public.categories to authenticated;
drop policy if exists "Admins manage categories" on public.categories;
create policy "Admins manage categories" on public.categories
for all to authenticated
using (exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'))
with check (exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));

grant update (logo_url, is_suspended, suspended_at, reapply_after, verification_status) on public.seller_profiles to authenticated;
grant delete on public.products to authenticated;
drop policy if exists "Admins delete products" on public.products;
create policy "Admins delete products" on public.products
for delete to authenticated
using (exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));

create or replace function public.admin_remove_seller(p_seller_id uuid)
returns timestamptz
language plpgsql
security definer
set search_path = public
as $$
declare v_until timestamptz := now() + interval '30 days';
begin
  if not exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin') then
    raise exception 'Admin access required';
  end if;
  update public.seller_profiles
    set is_suspended=true, suspended_at=now(), reapply_after=v_until, verification_status='rejected'
    where id=p_seller_id;
  if not found then raise exception 'Seller not found'; end if;
  update public.products set status='archived' where seller_id=p_seller_id;
  delete from public.seller_follows where seller_id=p_seller_id;
  return v_until;
end;
$$;
revoke all on function public.admin_remove_seller(uuid) from public, anon;
grant execute on function public.admin_remove_seller(uuid) to authenticated;

create or replace function public.admin_cleanup_expired_seller_products()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare v_deleted integer := 0;
begin
  if not exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin') then
    raise exception 'Admin access required';
  end if;
  delete from public.cart_items ci using public.products pr
    where ci.product_id=pr.id and pr.seller_id in
      (select id from public.seller_profiles where is_suspended and reapply_after <= now())
      and not exists (select 1 from public.order_items oi where oi.product_id=pr.id);
  delete from public.product_favorites pf using public.products pr
    where pf.product_id=pr.id and pr.seller_id in
      (select id from public.seller_profiles where is_suspended and reapply_after <= now())
      and not exists (select 1 from public.order_items oi where oi.product_id=pr.id);
  delete from public.product_reviews rv using public.products pr
    where rv.product_id=pr.id and pr.seller_id in
      (select id from public.seller_profiles where is_suspended and reapply_after <= now())
      and not exists (select 1 from public.order_items oi where oi.product_id=pr.id);
  delete from public.products pr
    where pr.seller_id in (select id from public.seller_profiles where is_suspended and reapply_after <= now())
      and not exists (select 1 from public.order_items oi where oi.product_id=pr.id);
  get diagnostics v_deleted = row_count;
  return v_deleted;
end;
$$;
revoke all on function public.admin_cleanup_expired_seller_products() from public, anon;
grant execute on function public.admin_cleanup_expired_seller_products() to authenticated;

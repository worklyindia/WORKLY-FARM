create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

create or replace function private.is_admin_user()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = (select auth.uid())
      and p.role = 'admin'::public.marketplace_role
  );
$$;

create or replace function private.seller_can_read_customer(p_customer_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (select auth.uid()) is not null
    and exists (
      select 1
      from public.orders o
      join public.order_items oi on oi.order_id = o.id
      join public.seller_profiles sp on sp.id = oi.seller_id
      where o.customer_id = p_customer_id
        and sp.user_id = (select auth.uid())
    );
$$;

revoke all on function private.is_admin_user() from public, anon;
revoke all on function private.seller_can_read_customer(uuid) from public, anon;
grant execute on function private.is_admin_user() to authenticated;
grant execute on function private.seller_can_read_customer(uuid) to authenticated;

drop policy if exists "Admins moderate seller applications" on public.seller_profiles;
create policy "Admins moderate seller applications"
on public.seller_profiles for update to authenticated
using (private.is_admin_user())
with check (private.is_admin_user());

drop policy if exists "Admins read all seller applications" on public.seller_profiles;
create policy "Admins read all seller applications"
on public.seller_profiles for select to authenticated
using (private.is_admin_user());

drop policy if exists "Sellers read customer contact for their orders" on public.profiles;
create policy "Sellers read customer contact for their orders"
on public.profiles for select to authenticated
using (private.seller_can_read_customer(id));

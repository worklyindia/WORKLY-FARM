-- Revos feature parity groundwork on the existing WORKLY FARM Supabase backend.
-- Adds seller follows, scheduled product discounts, and seller-owned sales analytics.
-- No MongoDB/Firebase backend from the reference repository is introduced.

alter table public.products
  add column if not exists discount_percent numeric(5,2) not null default 0
    check (discount_percent >= 0 and discount_percent <= 90),
  add column if not exists discount_starts_at timestamptz,
  add column if not exists discount_ends_at timestamptz;

alter table public.products
  drop constraint if exists products_discount_window_check;
alter table public.products
  add constraint products_discount_window_check
  check (
    (discount_starts_at is null or discount_ends_at is null)
    or discount_ends_at > discount_starts_at
  );

create table if not exists public.seller_follows (
  follower_id uuid not null references public.profiles(id) on delete cascade,
  seller_id uuid not null references public.seller_profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, seller_id),
  check (follower_id <> (select user_id from public.seller_profiles where id = seller_id))
);

create index if not exists seller_follows_seller_created_idx
  on public.seller_follows(seller_id, created_at desc);

alter table public.seller_follows enable row level security;

drop policy if exists "Users read own seller follows" on public.seller_follows;
create policy "Users read own seller follows"
  on public.seller_follows for select to authenticated
  using (follower_id = (select auth.uid()));

drop policy if exists "Sellers read their follower list" on public.seller_follows;
create policy "Sellers read their follower list"
  on public.seller_follows for select to authenticated
  using (seller_id in (
    select s.id from public.seller_profiles s where s.user_id = (select auth.uid())
  ));

drop policy if exists "Users follow sellers as themselves" on public.seller_follows;
create policy "Users follow sellers as themselves"
  on public.seller_follows for insert to authenticated
  with check (
    follower_id = (select auth.uid())
    and exists (
      select 1 from public.seller_profiles s
      where s.id = seller_id and s.verification_status = 'approved'
        and s.user_id <> (select auth.uid())
    )
  );

drop policy if exists "Users unfollow sellers as themselves" on public.seller_follows;
create policy "Users unfollow sellers as themselves"
  on public.seller_follows for delete to authenticated
  using (follower_id = (select auth.uid()));

grant select, insert, delete on public.seller_follows to authenticated;

-- Exposes only a count, never the follower identities, to storefront visitors.
create or replace function public.get_seller_follower_count(p_seller_id uuid)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select count(*) from public.seller_follows sf
  join public.seller_profiles sp on sp.id = sf.seller_id
  where sf.seller_id = p_seller_id
    and sp.verification_status = 'approved';
$$;
revoke all on function public.get_seller_follower_count(uuid) from public;
grant execute on function public.get_seller_follower_count(uuid) to anon, authenticated;

-- Seller-only monthly performance: completed fulfilments and item revenue.
create or replace function public.get_my_seller_monthly_sales()
returns table (
  month_start date,
  delivered_orders bigint,
  gross_sales numeric
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_seller_id uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;

  select s.id into v_seller_id
  from public.seller_profiles s
  where s.user_id = auth.uid()
    and s.verification_status = 'approved';

  if v_seller_id is null then raise exception 'Approved seller account required'; end if;

  return query
    select
      date_trunc('month', o.created_at)::date as month_start,
      count(distinct o.id)::bigint as delivered_orders,
      coalesce(sum(oi.quantity * oi.unit_price), 0)::numeric as gross_sales
    from public.seller_order_fulfillments f
    join public.orders o on o.id = f.order_id
    join public.order_items oi
      on oi.order_id = f.order_id and oi.seller_id = f.seller_id
    where f.seller_id = v_seller_id
      and f.status = 'delivered'
      and o.created_at >= date_trunc('month', now()) - interval '11 months'
    group by date_trunc('month', o.created_at)
    order by month_start;
end;
$$;
revoke all on function public.get_my_seller_monthly_sales() from public, anon;
grant execute on function public.get_my_seller_monthly_sales() to authenticated;

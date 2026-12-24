create or replace function public.get_admin_seller_performance()
returns table (
  seller_id uuid,
  store_name text,
  follower_count bigint,
  active_products bigint,
  delivered_orders bigint,
  gross_sales numeric
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin'
  ) then
    raise exception 'Admin access required';
  end if;

  return query
  select
    s.id,
    s.store_name::text,
    coalesce(f.followers, 0)::bigint,
    coalesce(p.active_products, 0)::bigint,
    coalesce(d.delivered_orders, 0)::bigint,
    coalesce(d.gross_sales, 0)::numeric
  from public.seller_profiles s
  left join lateral (
    select count(*)::bigint as followers
    from public.seller_follows sf where sf.seller_id = s.id
  ) f on true
  left join lateral (
    select count(*)::bigint as active_products
    from public.products pr where pr.seller_id = s.id and pr.status = 'active'
  ) p on true
  left join lateral (
    select count(distinct ff.order_id)::bigint as delivered_orders,
      coalesce(sum(oi.quantity * oi.unit_price), 0)::numeric as gross_sales
    from public.seller_order_fulfillments ff
    join public.order_items oi on oi.order_id = ff.order_id and oi.seller_id = ff.seller_id
    where ff.seller_id = s.id and ff.status = 'delivered'
  ) d on true
  where s.verification_status = 'approved'
  order by coalesce(d.gross_sales, 0) desc, s.store_name;
end;
$$;
revoke all on function public.get_admin_seller_performance() from public, anon;
grant execute on function public.get_admin_seller_performance() to authenticated;
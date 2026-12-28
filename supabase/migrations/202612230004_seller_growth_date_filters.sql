create or replace function public.get_my_seller_sales_summary(p_since timestamptz)
returns table(delivered_orders bigint, gross_sales numeric)
language plpgsql
security definer
set search_path=public
as $$
declare v_seller_id uuid;
begin
  select id into v_seller_id from public.seller_profiles
  where user_id=(select auth.uid()) and verification_status='approved' and not is_suspended;
  if v_seller_id is null then raise exception 'Approved seller account required'; end if;
  return query
  select count(distinct o.id)::bigint,
         coalesce(sum(oi.quantity * oi.unit_price),0)::numeric
  from public.seller_order_fulfillments f
  join public.orders o on o.id=f.order_id
  join public.order_items oi on oi.order_id=o.id and oi.seller_id=v_seller_id
  where f.seller_id=v_seller_id and f.status='delivered'
    and o.created_at >= p_since;
end;
$$;
revoke all on function public.get_my_seller_sales_summary(timestamptz) from public, anon;
grant execute on function public.get_my_seller_sales_summary(timestamptz) to authenticated;

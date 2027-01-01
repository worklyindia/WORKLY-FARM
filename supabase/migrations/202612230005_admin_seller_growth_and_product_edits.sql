grant update (name,description,price,unit,available_quantity,category_id,image_paths,status,discount_percent,discount_starts_at,discount_ends_at) on public.products to authenticated;
create or replace function public.admin_get_seller_sales_summary(p_seller_id uuid,p_since timestamptz)
returns table(delivered_orders bigint,gross_sales numeric)
language plpgsql security definer set search_path=public as $$
begin
 if not exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin') then raise exception 'Admin access required'; end if;
 return query
 select count(distinct o.id)::bigint,coalesce(sum(oi.quantity*oi.unit_price),0)::numeric
 from public.seller_order_fulfillments f
 join public.orders o on o.id=f.order_id
 join public.order_items oi on oi.order_id=o.id and oi.seller_id=p_seller_id
 where f.seller_id=p_seller_id and f.status='delivered' and o.created_at>=p_since;
end; $$;
revoke all on function public.admin_get_seller_sales_summary(uuid,timestamptz) from public,anon;
grant execute on function public.admin_get_seller_sales_summary(uuid,timestamptz) to authenticated;

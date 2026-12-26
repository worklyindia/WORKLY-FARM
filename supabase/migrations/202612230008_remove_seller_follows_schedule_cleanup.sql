-- Remove the seller-follow feature completely; seller growth is sales-only.
drop function if exists public.get_admin_seller_performance();
drop function if exists public.get_seller_follower_count(uuid);
drop table if exists public.seller_follows;

create function public.get_admin_seller_performance()
returns table(seller_id uuid,store_name text,active_products bigint,delivered_orders bigint,gross_sales numeric)
language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or not exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin') then
   raise exception 'Admin access required';
 end if;
 return query
 select s.id,s.store_name::text,
   coalesce(p.active_products,0)::bigint,
   coalesce(d.delivered_orders,0)::bigint,
   coalesce(d.gross_sales,0)::numeric
 from public.seller_profiles s
 left join lateral(select count(*)::bigint active_products from public.products pr where pr.seller_id=s.id and pr.status='active') p on true
 left join lateral(
   select count(distinct ff.order_id)::bigint delivered_orders,
     coalesce(sum(oi.quantity*oi.unit_price),0)::numeric gross_sales
   from public.seller_order_fulfillments ff
   join public.order_items oi on oi.order_id=ff.order_id and oi.seller_id=ff.seller_id
   where ff.seller_id=s.id and ff.status='delivered'
 ) d on true
 where s.verification_status='approved' and not s.is_suspended
 order by coalesce(d.gross_sales,0) desc,s.store_name;
end;
$$;
revoke all on function public.get_admin_seller_performance() from public,anon;
grant execute on function public.get_admin_seller_performance() to authenticated;

-- Run product cleanup automatically every day after the 30-day seller suspension window.
create extension if not exists pg_cron;
create or replace function public.cleanup_expired_seller_products_job()
returns integer language plpgsql security definer set search_path=public as $$
declare v_deleted integer:=0;
begin
 delete from public.cart_items ci using public.products pr
 where ci.product_id=pr.id
   and pr.seller_id in(select id from public.seller_profiles where is_suspended and reapply_after<=now())
   and not exists(select 1 from public.order_items oi where oi.product_id=pr.id);
 delete from public.product_favorites pf using public.products pr
 where pf.product_id=pr.id
   and pr.seller_id in(select id from public.seller_profiles where is_suspended and reapply_after<=now())
   and not exists(select 1 from public.order_items oi where oi.product_id=pr.id);
 delete from public.product_reviews rv using public.products pr
 where rv.product_id=pr.id
   and pr.seller_id in(select id from public.seller_profiles where is_suspended and reapply_after<=now())
   and not exists(select 1 from public.order_items oi where oi.product_id=pr.id);
 delete from public.products pr
 where pr.seller_id in(select id from public.seller_profiles where is_suspended and reapply_after<=now())
   and not exists(select 1 from public.order_items oi where oi.product_id=pr.id);
 get diagnostics v_deleted=row_count;
 return v_deleted;
end;
$$;
revoke all on function public.cleanup_expired_seller_products_job() from public,anon,authenticated;
select cron.unschedule(jobid) from cron.job where jobname='workly-farm-expired-seller-cleanup';
select cron.schedule('workly-farm-expired-seller-cleanup','30 3 * * *','select public.cleanup_expired_seller_products_job();');

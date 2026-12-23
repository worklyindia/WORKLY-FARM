create or replace function public.admin_delete_product(p_product_id uuid)
returns boolean language plpgsql security definer set search_path=public as $$
declare v_has_orders boolean;
begin
 if not exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin') then raise exception 'Admin access required'; end if;
 select exists(select 1 from public.order_items oi where oi.product_id=p_product_id) into v_has_orders;
 if v_has_orders then
   update public.products set status='archived' where id=p_product_id;
   return false;
 end if;
 delete from public.cart_items where product_id=p_product_id;
 delete from public.product_favorites where product_id=p_product_id;
 delete from public.product_reviews where product_id=p_product_id;
 delete from public.products where id=p_product_id;
 return true;
end; $$;
revoke all on function public.admin_delete_product(uuid) from public,anon;
grant execute on function public.admin_delete_product(uuid) to authenticated;

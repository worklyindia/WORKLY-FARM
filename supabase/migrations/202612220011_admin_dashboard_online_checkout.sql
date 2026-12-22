-- Admin dashboard read access and online checkout order creation.
drop policy if exists "Admins read all orders" on public.orders;
create policy "Admins read all orders" on public.orders for select to authenticated
using (exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));
drop policy if exists "Admins read all order items" on public.order_items;
create policy "Admins read all order items" on public.order_items for select to authenticated
using (exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));
drop policy if exists "Admins read all seller fulfilments" on public.seller_order_fulfillments;
create policy "Admins read all seller fulfilments" on public.seller_order_fulfillments for select to authenticated
using (exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));
create or replace function public.place_order_from_cart_with_method(p_delivery_address jsonb,p_payment_method text)
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_order uuid; v_subtotal numeric(12,2);
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if p_payment_method not in ('cod','razorpay') then raise exception 'Unsupported payment method'; end if;
 if p_delivery_address is null or jsonb_typeof(p_delivery_address)<>'object'
  or coalesce(p_delivery_address->>'name','')='' or coalesce(p_delivery_address->>'phone','')=''
  or coalesce(p_delivery_address->>'address','')='' or coalesce(p_delivery_address->>'pincode','')='' then
  raise exception 'Complete delivery name, phone, address and pincode'; end if;
 perform c.id from public.cart_items c where c.user_id=v_user order by c.id for update;
 perform p.id from public.products p join public.cart_items c on c.product_id=p.id where c.user_id=v_user order by p.id for update of p;
 if not exists(select 1 from public.cart_items c where c.user_id=v_user) then raise exception 'Cart is empty'; end if;
 if exists(select 1 from public.cart_items c join public.products p on p.id=c.product_id where c.user_id=v_user and (p.status<>'active' or p.available_quantity<c.quantity)) then raise exception 'One or more products are unavailable or out of stock'; end if;
 select sum(c.quantity*p.price) into v_subtotal from public.cart_items c join public.products p on p.id=c.product_id where c.user_id=v_user;
 insert into public.orders(customer_id,status,subtotal,delivery_address,payment_method,payment_status) values(v_user,'pending',v_subtotal,p_delivery_address,p_payment_method,'pending') returning id into v_order;
 insert into public.order_items(order_id,product_id,seller_id,quantity,unit_price) select v_order,p.id,p.seller_id,c.quantity,p.price from public.cart_items c join public.products p on p.id=c.product_id where c.user_id=v_user;
 update public.products p set available_quantity=p.available_quantity-c.quantity,updated_at=now() from public.cart_items c where c.user_id=v_user and c.product_id=p.id;
 delete from public.cart_items where user_id=v_user;
 return v_order;
end $$;
revoke all on function public.place_order_from_cart_with_method(jsonb,text) from public,anon;
grant execute on function public.place_order_from_cart_with_method(jsonb,text) to authenticated;

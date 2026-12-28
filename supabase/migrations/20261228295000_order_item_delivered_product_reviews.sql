alter table public.product_reviews add column if not exists order_item_id uuid references public.order_items(id) on delete cascade;
alter table public.product_reviews drop constraint if exists product_reviews_product_id_customer_id_key;
drop index if exists public.product_reviews_order_item_unique;
do $ begin
  if not exists (select 1 from pg_constraint where conrelid='public.product_reviews'::regclass and conname='product_reviews_order_item_id_key') then
    alter table public.product_reviews add constraint product_reviews_order_item_id_key unique(order_item_id);
  end if;
end $;
create or replace function public.validate_product_order_review() returns trigger language plpgsql security definer set search_path=''
as $$ declare v_product uuid;v_customer uuid;v_status text;begin
 if new.order_item_id is null then raise exception 'A delivered order item is required';end if;
 select oi.product_id,o.customer_id,o.status::text into v_product,v_customer,v_status from public.order_items oi join public.orders o on o.id=oi.order_id where oi.id=new.order_item_id;
 if v_product is null or v_product<>new.product_id then raise exception 'Review product does not match order item';end if;
 if v_customer<>(select auth.uid()) or new.customer_id<>(select auth.uid()) then raise exception 'Only the purchasing customer can review';end if;
 if v_status<>'delivered' then raise exception 'Reviews are available only after delivery';end if;
 if tg_op='UPDATE' and (new.order_item_id<>old.order_item_id or new.product_id<>old.product_id or new.customer_id<>old.customer_id) then raise exception 'Review identity cannot be changed';end if;
 new.updated_at=now();return new;end;$$;
drop trigger if exists validate_product_order_review on public.product_reviews;
create trigger validate_product_order_review before insert or update on public.product_reviews for each row execute function public.validate_product_order_review();
drop policy if exists "Verified buyers can review products" on public.product_reviews;
create policy "Delivered buyers can review order items" on public.product_reviews for insert to authenticated with check(customer_id=(select auth.uid()) and order_item_id is not null and exists(select 1 from public.order_items oi join public.orders o on o.id=oi.order_id where oi.id=product_reviews.order_item_id and oi.product_id=product_reviews.product_id and o.customer_id=(select auth.uid()) and o.status='delivered'));
drop policy if exists "Customers update their own product reviews" on public.product_reviews;
create policy "Customers edit their delivered order item review" on public.product_reviews for update to authenticated using(customer_id=(select auth.uid())) with check(customer_id=(select auth.uid()) and order_item_id is not null and exists(select 1 from public.order_items oi join public.orders o on o.id=oi.order_id where oi.id=product_reviews.order_item_id and oi.product_id=product_reviews.product_id and o.customer_id=(select auth.uid()) and o.status='delivered'));
revoke delete on public.product_reviews from anon,authenticated;
grant select,insert,update on public.product_reviews to anon,authenticated;

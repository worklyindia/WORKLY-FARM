-- Per-seller fulfilment for multi-vendor orders.
create table if not exists public.seller_order_fulfillments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  seller_id uuid not null references public.seller_profiles(id) on delete restrict,
  status text not null default 'pending'
    check (status in ('pending','confirmed','packed','shipped','delivered','cancelled')),
  updated_at timestamptz not null default now(),
  unique (order_id, seller_id)
);
alter table public.seller_order_fulfillments enable row level security;

insert into public.seller_order_fulfillments (order_id, seller_id)
select distinct order_id, seller_id from public.order_items
on conflict (order_id, seller_id) do nothing;

create or replace function public.create_seller_fulfilment_for_order_item()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.seller_order_fulfillments (order_id, seller_id)
  values (new.order_id, new.seller_id)
  on conflict (order_id, seller_id) do nothing;
  return new;
end;
$$;
drop trigger if exists on_order_item_create_seller_fulfilment on public.order_items;
create trigger on_order_item_create_seller_fulfilment
after insert on public.order_items
for each row execute procedure public.create_seller_fulfilment_for_order_item();

create policy "Sellers and customers read relevant order items"
on public.order_items for select to authenticated
using (
  order_id in (select o.id from public.orders o where o.customer_id = (select auth.uid()))
  or seller_id in (select s.id from public.seller_profiles s where s.user_id = (select auth.uid()))
  or exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin')
);

create policy "Sellers read orders containing their items"
on public.orders for select to authenticated
using (
  customer_id = (select auth.uid())
  or exists (
    select 1 from public.order_items oi
    join public.seller_profiles sp on sp.id = oi.seller_id
    where oi.order_id = orders.id and sp.user_id = (select auth.uid())
  )
  or exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin')
);

create policy "Participants read seller fulfilments"
on public.seller_order_fulfillments for select to authenticated
using (
  exists (select 1 from public.seller_profiles s where s.id = seller_id and s.user_id = (select auth.uid()))
  or exists (select 1 from public.orders o where o.id = order_id and o.customer_id = (select auth.uid()))
  or exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin')
);
grant select on public.seller_order_fulfillments to authenticated;

create or replace function public.update_seller_order_fulfilment(p_order_id uuid, p_status text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_seller uuid;
  v_current text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_status not in ('confirmed','packed','shipped','delivered','cancelled') then
    raise exception 'Invalid fulfilment status';
  end if;
  select id into v_seller from public.seller_profiles
    where user_id = auth.uid() and verification_status = 'approved';
  if v_seller is null then raise exception 'Approved seller account required'; end if;

  select status into v_current from public.seller_order_fulfillments
    where order_id = p_order_id and seller_id = v_seller
    for update;
  if v_current is null then raise exception 'Order not found for this seller'; end if;

  if not (
    (v_current = 'pending' and p_status in ('confirmed','cancelled'))
    or (v_current = 'confirmed' and p_status in ('packed','cancelled'))
    or (v_current = 'packed' and p_status = 'shipped')
    or (v_current = 'shipped' and p_status = 'delivered')
  ) then raise exception 'Invalid status transition: % to %', v_current, p_status; end if;

  update public.seller_order_fulfillments
    set status = p_status, updated_at = now()
    where order_id = p_order_id and seller_id = v_seller;
end;
$$;
revoke all on function public.update_seller_order_fulfilment(uuid, text) from public, anon;
grant execute on function public.update_seller_order_fulfilment(uuid, text) to authenticated;
revoke all on function public.create_seller_fulfilment_for_order_item() from public, anon, authenticated;

-- Cancellation is allowed only until the delivery partner physically picks up the parcel.
create or replace function public.order_has_courier_handover(p_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.shiprocket_shipments s
    where s.order_id = p_order_id
      and (
        lower(replace(replace(coalesce(s.current_status, ''), '_', ' '), '-', ' ')) ~
          '(picked[[:space:]]*up|in[[:space:]]*transit|out[[:space:]]*for[[:space:]]*delivery|delivered)'
        or lower(coalesce(s.pickup_status, '')) in ('picked_up', 'picked up', 'completed')
      )
  );
$$;

revoke all on function public.order_has_courier_handover(uuid) from public, anon;
grant execute on function public.order_has_courier_handover(uuid) to authenticated;

drop policy if exists "Customers request own cancellable orders" on public.customer_order_cancellation_requests;
create policy "Customers request own cancellable orders"
on public.customer_order_cancellation_requests
for insert to authenticated
with check (
  customer_id = (select auth.uid())
  and exists (
    select 1 from public.orders o
    where o.id = order_id
      and o.customer_id = (select auth.uid())
      and o.status in ('pending', 'confirmed')
  )
  and not public.order_has_courier_handover(order_id)
);

create or replace function public.prevent_cancellation_after_courier_handover()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if lower(coalesce(new.status, '')) = 'cancelled'
     and lower(coalesce(old.status, '')) <> 'cancelled'
     and public.order_has_courier_handover(old.id) then
    raise exception 'Order cannot be cancelled after the parcel has been handed over to the delivery partner.';
  end if;
  return new;
end;
$$;

drop trigger if exists prevent_cancellation_after_courier_handover on public.orders;
create trigger prevent_cancellation_after_courier_handover
before update of status on public.orders
for each row
execute function public.prevent_cancellation_after_courier_handover();

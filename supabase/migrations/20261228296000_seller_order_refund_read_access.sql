-- Seller read-only access to contact, shipment and refund details for orders containing their products.
drop policy if exists "Sellers read customer contact for their orders" on public.profiles;
create policy "Sellers read customer contact for their orders"
on public.profiles for select to authenticated
using (
  exists (
    select 1 from public.orders o
    join public.order_items oi on oi.order_id=o.id
    join public.seller_profiles sp on sp.id=oi.seller_id
    where o.customer_id=profiles.id and sp.user_id=(select auth.uid())
  )
);

drop policy if exists "Sellers read shipments for their orders" on public.shiprocket_shipments;
create policy "Sellers read shipments for their orders"
on public.shiprocket_shipments for select to authenticated
using (
  exists (
    select 1 from public.order_items oi
    join public.seller_profiles sp on sp.id=oi.seller_id
    where oi.order_id=shiprocket_shipments.order_id and sp.user_id=(select auth.uid())
  )
);

drop policy if exists "Sellers read tracking events for their orders" on public.shiprocket_tracking_events;
create policy "Sellers read tracking events for their orders"
on public.shiprocket_tracking_events for select to authenticated
using (
  exists (
    select 1 from public.shiprocket_shipments sh
    join public.order_items oi on oi.order_id=sh.order_id
    join public.seller_profiles sp on sp.id=oi.seller_id
    where sh.id=shiprocket_tracking_events.shipment_id and sp.user_id=(select auth.uid())
  )
);

drop policy if exists "Sellers read refund requests for their orders" on public.order_refund_requests;
create policy "Sellers read refund requests for their orders"
on public.order_refund_requests for select to authenticated
using (
  exists (
    select 1 from public.order_items oi
    join public.seller_profiles sp on sp.id=oi.seller_id
    where oi.order_id=order_refund_requests.order_id and sp.user_id=(select auth.uid())
  )
);
grant select on public.shiprocket_shipments, public.shiprocket_tracking_events, public.order_refund_requests to authenticated;

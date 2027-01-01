revoke all on function public.order_has_courier_handover(uuid) from public;
revoke all on function public.order_has_courier_handover(uuid) from anon;
revoke all on function public.order_has_courier_handover(uuid) from authenticated;
grant execute on function public.order_has_courier_handover(uuid) to service_role;

revoke execute on function public.get_customer_protection_status(uuid) from public, anon;
grant execute on function public.get_customer_protection_status(uuid) to authenticated;

revoke execute on function public.get_customer_trust_stats(uuid) from public, anon;
grant execute on function public.get_customer_trust_stats(uuid) to authenticated;

revoke execute on function public.get_seller_protection_status(uuid) from public, anon;
grant execute on function public.get_seller_protection_status(uuid) to authenticated;

revoke execute on function public.prevent_cancellation_after_courier_handover() from public, anon, authenticated;

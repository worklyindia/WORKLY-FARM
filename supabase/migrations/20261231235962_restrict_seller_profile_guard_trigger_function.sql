revoke all on function public.guard_seller_profile_protected_fields() from public, anon, authenticated;
grant execute on function public.guard_seller_profile_protected_fields() to service_role;
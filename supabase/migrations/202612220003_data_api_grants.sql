-- Explicit Data API grants and function execution hardening.
-- RLS remains the row-level authorization layer.

revoke all on function public.handle_new_user() from public, anon, authenticated;

revoke all on public.categories from anon, authenticated;
grant select on public.categories to anon, authenticated;

revoke all on public.orders from anon, authenticated;
grant select, insert on public.orders to authenticated;

revoke all on public.order_items from anon, authenticated;
grant select on public.order_items to authenticated;

-- Sequence/table grants stay least-privilege. No service_role key belongs in a mobile app.

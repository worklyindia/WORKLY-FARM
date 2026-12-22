-- Prevent direct API invocation of the internal RLS bootstrap helper.
revoke all on function public.rls_auto_enable() from public, anon, authenticated;

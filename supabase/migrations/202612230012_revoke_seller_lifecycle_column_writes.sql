-- Lifecycle columns are writable only through guarded SECURITY DEFINER admin/reapply RPCs.
revoke update (is_suspended,suspended_at,reapply_after) on public.seller_profiles from authenticated;

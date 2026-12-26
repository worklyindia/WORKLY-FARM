-- Permit authenticated seller clients to insert product rows through the Data API.
-- Row-level security remains enabled. The existing "Approved sellers create pending products"
-- policy restricts inserts to the caller's approved seller profile and pending_review status.
grant insert on table public.products to authenticated;

-- Keep the existing canonical customer-support status index and remove the duplicate.
drop index if exists public.idx_customer_support_status_created;

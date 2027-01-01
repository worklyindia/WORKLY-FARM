-- Sellers may update only promotion fields on products.
-- Row ownership and approved-seller restrictions remain enforced by existing RLS policies.
grant update (discount_percent, discount_starts_at, discount_ends_at)
on table public.products to authenticated;

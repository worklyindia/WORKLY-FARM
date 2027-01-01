-- Seller legal billing identity and per-product GST metadata for accurate marketplace invoices.
-- Values are intentionally nullable: invoices must not invent seller tax identity or tax rates.
ALTER TABLE public.seller_profiles
  ADD COLUMN IF NOT EXISTS legal_business_name text,
  ADD COLUMN IF NOT EXISTS billing_address text,
  ADD COLUMN IF NOT EXISTS billing_city text,
  ADD COLUMN IF NOT EXISTS billing_state text,
  ADD COLUMN IF NOT EXISTS billing_pincode text,
  ADD COLUMN IF NOT EXISTS gstin text,
  ADD COLUMN IF NOT EXISTS gst_registered boolean NOT NULL DEFAULT false;

ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS gst_rate numeric(5,2),
  ADD COLUMN IF NOT EXISTS gst_price_inclusive boolean NOT NULL DEFAULT false;

ALTER TABLE public.products
  ADD CONSTRAINT products_gst_rate_valid
  CHECK (gst_rate IS NULL OR (gst_rate >= 0 AND gst_rate <= 100))
  NOT VALID;

COMMENT ON COLUMN public.seller_profiles.legal_business_name IS
  'Seller legal name printed on seller-issued invoices; never infer from store name.';
COMMENT ON COLUMN public.seller_profiles.gstin IS
  'Seller GSTIN entered by seller; must be verified before tax invoice use.';
COMMENT ON COLUMN public.products.gst_rate IS
  'Seller-declared GST rate percentage; nullable when not supplied/verified.';

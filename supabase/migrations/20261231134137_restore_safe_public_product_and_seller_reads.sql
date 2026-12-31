DROP POLICY IF EXISTS "Read products in customer's delivery country or own" ON public.products;

CREATE POLICY "Read India active products publicly"
ON public.products
FOR SELECT
TO anon
USING (
  status = 'active'
  AND EXISTS (
    SELECT 1
    FROM public.seller_profiles AS sp
    WHERE sp.id = products.seller_id
      AND upper(coalesce(nullif(btrim(sp.pickup_country_code), ''), 'IN')) = 'IN'
  )
);

REVOKE ALL PRIVILEGES ON TABLE public.seller_profiles FROM anon;
REVOKE ALL PRIVILEGES (
  id, store_name, logo_url, seller_code, district, state, pickup_country_code,
  address, billing_address, billing_city, billing_pincode, billing_state,
  delivery_charge_payer, gst_registered, gstin, is_suspended, legal_business_name,
  owner_name, pickup_address_line1, pickup_address_line2, pickup_address_verified,
  pickup_city, pickup_contact_name, pickup_country, pickup_district, pickup_email,
  pickup_landmark, pickup_phone, pickup_pincode, pickup_state,
  reapply_after, shiprocket_pickup_location_name, suspended_at, user_id,
  verification_status, created_at
) ON TABLE public.seller_profiles FROM anon;

GRANT SELECT (id, store_name, logo_url, seller_code, district, state, pickup_country_code)
ON TABLE public.seller_profiles TO anon;

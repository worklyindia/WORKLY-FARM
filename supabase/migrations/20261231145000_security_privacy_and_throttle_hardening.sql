-- Keep approved seller discovery data separate from private seller onboarding and billing data.
DROP VIEW IF EXISTS public.seller_profiles_public;
CREATE TABLE IF NOT EXISTS public.seller_profiles_public (
  id uuid PRIMARY KEY REFERENCES public.seller_profiles(id) ON DELETE CASCADE,
  store_name text,
  logo_url text,
  seller_code text,
  district text,
  state text,
  pickup_country_code text,
  is_public boolean NOT NULL DEFAULT false,
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.seller_profiles_public ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.seller_profiles_public FROM anon, authenticated;
GRANT SELECT ON public.seller_profiles_public TO anon, authenticated;
DROP POLICY IF EXISTS "Public can read approved seller cards" ON public.seller_profiles_public;
CREATE POLICY "Public can read approved seller cards" ON public.seller_profiles_public
FOR SELECT TO anon, authenticated USING (is_public = true);

CREATE OR REPLACE FUNCTION public.sync_seller_public_profile()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  INSERT INTO public.seller_profiles_public(id,store_name,logo_url,seller_code,district,state,pickup_country_code,is_public,updated_at)
  VALUES (NEW.id,NEW.store_name,NEW.logo_url,NEW.seller_code,NEW.district,NEW.state,COALESCE(NEW.pickup_country_code,'IN'),
          NEW.verification_status='approved' AND COALESCE(NEW.is_suspended,false)=false,now())
  ON CONFLICT (id) DO UPDATE SET store_name=EXCLUDED.store_name,logo_url=EXCLUDED.logo_url,
    seller_code=EXCLUDED.seller_code,district=EXCLUDED.district,state=EXCLUDED.state,
    pickup_country_code=EXCLUDED.pickup_country_code,is_public=EXCLUDED.is_public,updated_at=now();
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.sync_seller_public_profile() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS seller_profiles_public_sync ON public.seller_profiles;
CREATE TRIGGER seller_profiles_public_sync
AFTER INSERT OR UPDATE OF store_name,logo_url,seller_code,district,state,pickup_country_code,verification_status,is_suspended
ON public.seller_profiles FOR EACH ROW EXECUTE FUNCTION public.sync_seller_public_profile();

INSERT INTO public.seller_profiles_public(id,store_name,logo_url,seller_code,district,state,pickup_country_code,is_public)
SELECT id,store_name,logo_url,seller_code,district,state,COALESCE(pickup_country_code,'IN'),
       verification_status='approved' AND COALESCE(is_suspended,false)=false
FROM public.seller_profiles
ON CONFLICT (id) DO UPDATE SET store_name=EXCLUDED.store_name,logo_url=EXCLUDED.logo_url,
seller_code=EXCLUDED.seller_code,district=EXCLUDED.district,state=EXCLUDED.state,
pickup_country_code=EXCLUDED.pickup_country_code,is_public=EXCLUDED.is_public,updated_at=now();

DO $$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='products_public_seller_profile_fk') THEN
  ALTER TABLE public.products ADD CONSTRAINT products_public_seller_profile_fk FOREIGN KEY (seller_id) REFERENCES public.seller_profiles_public(id) NOT VALID;
  ALTER TABLE public.products VALIDATE CONSTRAINT products_public_seller_profile_fk;
 END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='order_items_public_seller_profile_fk') THEN
  ALTER TABLE public.order_items ADD CONSTRAINT order_items_public_seller_profile_fk FOREIGN KEY (seller_id) REFERENCES public.seller_profiles_public(id) NOT VALID;
  ALTER TABLE public.order_items VALIDATE CONSTRAINT order_items_public_seller_profile_fk;
 END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='seller_order_fulfillments_public_seller_profile_fk') THEN
  ALTER TABLE public.seller_order_fulfillments ADD CONSTRAINT seller_order_fulfillments_public_seller_profile_fk FOREIGN KEY (seller_id) REFERENCES public.seller_profiles_public(id) NOT VALID;
  ALTER TABLE public.seller_order_fulfillments VALIDATE CONSTRAINT seller_order_fulfillments_public_seller_profile_fk;
 END IF;
END $$;

DROP POLICY IF EXISTS "Authenticated read approved stores own or admin" ON public.seller_profiles;
CREATE POLICY "Authenticated read own seller profile or admin" ON public.seller_profiles
FOR SELECT TO authenticated USING (user_id=(SELECT auth.uid()) OR private.is_admin_user());
DROP POLICY IF EXISTS "Read approved stores or own store" ON public.seller_profiles;
CREATE POLICY "Read own seller profile or admin" ON public.seller_profiles
FOR SELECT TO anon USING (false);

CREATE OR REPLACE FUNCTION public.get_order_seller_invoice_profile(p_order_id uuid, p_seller_id uuid)
RETURNS TABLE(id uuid,seller_code text,store_name text,legal_business_name text,billing_address text,billing_city text,billing_state text,billing_pincode text,gstin text,gst_registered boolean,state text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, private
AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS (SELECT 1 FROM public.orders o WHERE o.id=p_order_id AND (o.customer_id=v_uid OR private.is_admin_user())) THEN
  RAISE EXCEPTION 'Order access denied' USING ERRCODE='42501';
 END IF;
 RETURN QUERY SELECT sp.id,sp.seller_code,sp.store_name,sp.legal_business_name,sp.billing_address,sp.billing_city,sp.billing_state,sp.billing_pincode,sp.gstin,sp.gst_registered,sp.state
 FROM public.seller_profiles sp WHERE sp.id=p_seller_id AND EXISTS (SELECT 1 FROM public.order_items oi WHERE oi.order_id=p_order_id AND oi.seller_id=p_seller_id);
END;
$$;
REVOKE ALL ON FUNCTION public.get_order_seller_invoice_profile(uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_order_seller_invoice_profile(uuid,uuid) TO authenticated;

CREATE POLICY "Service role manages rate limit counters" ON public.api_rate_limits
FOR ALL TO service_role USING (true) WITH CHECK (true);

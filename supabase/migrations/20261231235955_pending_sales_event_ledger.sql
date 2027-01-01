-- Persist Pending Sales credits and pre-handover cancellation reversals without
-- changing the seller's Hold or Available wallet balances.
CREATE TABLE IF NOT EXISTS public.seller_wallet_pending_sales_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  seller_id uuid NOT NULL REFERENCES public.seller_profiles(id) ON DELETE CASCADE,
  order_id uuid NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  event_type text NOT NULL CHECK (event_type IN ('credit','debit')),
  amount numeric(12,2) NOT NULL CHECK (amount > 0),
  description text NOT NULL,
  reference_key text NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_seller_wallet_pending_sales_events_seller_created
  ON public.seller_wallet_pending_sales_events(seller_id, created_at DESC);

ALTER TABLE public.seller_wallet_pending_sales_events ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS seller_read_own_pending_sales_events ON public.seller_wallet_pending_sales_events;
CREATE POLICY seller_read_own_pending_sales_events
  ON public.seller_wallet_pending_sales_events
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.seller_profiles sp
      WHERE sp.id = seller_wallet_pending_sales_events.seller_id
        AND sp.user_id = auth.uid()
    )
    OR EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE p.id = auth.uid() AND p.role = 'admin'
    )
  );
GRANT SELECT ON public.seller_wallet_pending_sales_events TO authenticated;
GRANT ALL ON public.seller_wallet_pending_sales_events TO service_role;

CREATE OR REPLACE FUNCTION public.log_paid_order_pending_sales()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF lower(coalesce(NEW.payment_status,'')) IN ('paid','captured','completed','success')
     AND lower(NEW.status::text) NOT IN ('cancelled','canceled','refunded') THEN
    INSERT INTO public.seller_wallet_pending_sales_events(
      seller_id,order_id,event_type,amount,description,reference_key
    )
    SELECT oi.seller_id,oi.order_id,'credit',
           round((oi.quantity * oi.unit_price)::numeric,2),
           'Pending Sale Added',
           'pending:'||oi.id::text||':sale-credit'
    FROM public.order_items oi
    WHERE oi.order_id=NEW.id
      AND oi.seller_id IS NOT NULL
      AND oi.quantity > 0
      AND oi.unit_price > 0
    ON CONFLICT(reference_key) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_log_paid_order_pending_sales ON public.orders;
CREATE TRIGGER trg_log_paid_order_pending_sales
AFTER INSERT OR UPDATE OF payment_status ON public.orders
FOR EACH ROW
EXECUTE FUNCTION public.log_paid_order_pending_sales();

CREATE OR REPLACE FUNCTION public.log_paid_order_item_pending_sale()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.seller_id IS NOT NULL
     AND NEW.quantity > 0
     AND NEW.unit_price > 0
     AND EXISTS (
       SELECT 1 FROM public.orders o
       WHERE o.id=NEW.order_id
         AND lower(coalesce(o.payment_status,'')) IN ('paid','captured','completed','success')
         AND lower(o.status::text) NOT IN ('cancelled','canceled','refunded')
     ) THEN
    INSERT INTO public.seller_wallet_pending_sales_events(
      seller_id,order_id,event_type,amount,description,reference_key
    )
    VALUES(
      NEW.seller_id,NEW.order_id,'credit',
      round((NEW.quantity * NEW.unit_price)::numeric,2),
      'Pending Sale Added',
      'pending:'||NEW.id::text||':sale-credit'
    )
    ON CONFLICT(reference_key) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_log_paid_order_item_pending_sale ON public.order_items;
CREATE TRIGGER trg_log_paid_order_item_pending_sale
AFTER INSERT ON public.order_items
FOR EACH ROW
EXECUTE FUNCTION public.log_paid_order_item_pending_sale();

CREATE OR REPLACE FUNCTION public.reverse_pending_sales_on_pre_handover_cancel()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF lower(NEW.status::text) IN ('cancelled','canceled')
     AND lower(OLD.status::text) NOT IN ('cancelled','canceled')
     AND NOT EXISTS (
       SELECT 1
       FROM public.shiprocket_shipments s
       WHERE s.order_id=NEW.id
         AND (
           lower(coalesce(s.current_status,'')) LIKE '%picked up%'
           OR lower(coalesce(s.current_status,'')) LIKE '%pickup completed%'
           OR lower(coalesce(s.current_status,'')) LIKE '%in transit%'
           OR lower(coalesce(s.current_status,'')) LIKE '%shipment collected%'
           OR lower(coalesce(s.current_status,''))='shipped'
         )
     ) THEN
    INSERT INTO public.seller_wallet_pending_sales_events(
      seller_id,order_id,event_type,amount,description,reference_key
    )
    SELECT oi.seller_id,oi.order_id,'debit',
           round((oi.quantity * oi.unit_price)::numeric,2),
           'Pending Sale Reversed - Order Cancelled Before Courier Handover',
           'pending:'||oi.id::text||':sale-reversal'
    FROM public.order_items oi
    WHERE oi.order_id=NEW.id
      AND oi.seller_id IS NOT NULL
      AND oi.quantity > 0
      AND oi.unit_price > 0
      AND EXISTS (
        SELECT 1 FROM public.seller_wallet_pending_sales_events e
        WHERE e.reference_key='pending:'||oi.id::text||':sale-credit'
      )
    ON CONFLICT(reference_key) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_reverse_pending_sales_on_pre_handover_cancel ON public.orders;
CREATE TRIGGER trg_reverse_pending_sales_on_pre_handover_cancel
AFTER UPDATE OF status ON public.orders
FOR EACH ROW
EXECUTE FUNCTION public.reverse_pending_sales_on_pre_handover_cancel();

REVOKE ALL ON FUNCTION public.log_paid_order_pending_sales() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.log_paid_order_item_pending_sale() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.reverse_pending_sales_on_pre_handover_cancel() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.log_paid_order_pending_sales() TO service_role;
GRANT EXECUTE ON FUNCTION public.log_paid_order_item_pending_sale() TO service_role;
GRANT EXECUTE ON FUNCTION public.reverse_pending_sales_on_pre_handover_cancel() TO service_role;

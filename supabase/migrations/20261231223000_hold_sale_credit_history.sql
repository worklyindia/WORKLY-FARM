-- Persist the Pending Sales -> Hold Balance movement in the seller's activity ledger.
-- The hold RPC already increments hold_balance; this audit row must NOT change balances again.
CREATE OR REPLACE FUNCTION public.log_seller_wallet_hold_sale_credit()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_wallet_id uuid;
BEGIN
  INSERT INTO public.seller_wallets(seller_id)
  VALUES (NEW.seller_id)
  ON CONFLICT (seller_id) DO NOTHING;

  SELECT id INTO v_wallet_id
  FROM public.seller_wallets
  WHERE seller_id = NEW.seller_id;

  INSERT INTO public.seller_wallet_transactions(
    seller_id, wallet_id, shipment_id, order_id,
    transaction_type, amount, description, reference_key
  )
  VALUES (
    NEW.seller_id, v_wallet_id, NEW.shipment_id, NEW.order_id,
    'credit', NEW.gross_sale, 'Product Sale Moved To Hold Balance',
    'hold:' || NEW.id::text || ':sale-credit'
  )
  ON CONFLICT (reference_key) DO NOTHING;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_log_seller_wallet_hold_sale_credit
ON public.seller_wallet_holds;

CREATE TRIGGER trg_log_seller_wallet_hold_sale_credit
AFTER INSERT ON public.seller_wallet_holds
FOR EACH ROW
EXECUTE FUNCTION public.log_seller_wallet_hold_sale_credit();

-- Backfill audit entries for holds created before this trigger.
INSERT INTO public.seller_wallet_transactions(
  seller_id, wallet_id, shipment_id, order_id,
  transaction_type, amount, description, reference_key
)
SELECT
  h.seller_id, w.id, h.shipment_id, h.order_id,
  'credit', h.gross_sale, 'Product Sale Moved To Hold Balance',
  'hold:' || h.id::text || ':sale-credit'
FROM public.seller_wallet_holds h
JOIN public.seller_wallets w ON w.seller_id = h.seller_id
ON CONFLICT (reference_key) DO NOTHING;

REVOKE ALL ON FUNCTION public.log_seller_wallet_hold_sale_credit() FROM PUBLIC, anon, authenticated;

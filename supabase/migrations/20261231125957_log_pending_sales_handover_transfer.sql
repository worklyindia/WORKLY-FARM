-- Record Pending Sales -> Hold transfer as an auditable debit event.
-- Hold credits and actual wallet balances remain owned by the existing ledger functions.
CREATE OR REPLACE FUNCTION public.log_pending_sales_handover_transfer()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  INSERT INTO public.seller_wallet_pending_sales_events(
    seller_id, order_id, event_type, amount, description, reference_key
  )
  SELECT oi.seller_id, oi.order_id, 'credit',
         round((oi.quantity * oi.unit_price)::numeric, 2),
         'Pending Sale Added',
         'pending:' || oi.id::text || ':sale-credit'
  FROM public.order_items oi
  WHERE oi.order_id = NEW.order_id
    AND oi.seller_id = NEW.seller_id
    AND oi.quantity > 0
    AND oi.unit_price > 0
    AND EXISTS (
      SELECT 1 FROM public.orders o
      WHERE o.id = NEW.order_id
        AND lower(coalesce(o.payment_status, '')) IN ('paid','captured','completed','success')
    )
  ON CONFLICT (reference_key) DO NOTHING;

  INSERT INTO public.seller_wallet_pending_sales_events(
    seller_id, order_id, event_type, amount, description, reference_key
  )
  SELECT NEW.seller_id, NEW.order_id, 'debit', round(NEW.gross_sale, 2),
         'Pending Sale Transferred To Hold Balance',
         'pending:hold:' || NEW.id::text || ':handover-transfer'
  WHERE NEW.gross_sale > 0
    AND EXISTS (
      SELECT 1 FROM public.seller_wallet_pending_sales_events e
      WHERE e.seller_id = NEW.seller_id
        AND e.order_id = NEW.order_id
        AND e.event_type = 'credit'
        AND e.reference_key LIKE 'pending:%:sale-credit'
    )
  ON CONFLICT (reference_key) DO NOTHING;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_log_pending_sales_handover_transfer ON public.seller_wallet_holds;
CREATE TRIGGER trg_log_pending_sales_handover_transfer
AFTER INSERT ON public.seller_wallet_holds
FOR EACH ROW
EXECUTE FUNCTION public.log_pending_sales_handover_transfer();

REVOKE ALL ON FUNCTION public.log_pending_sales_handover_transfer() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.log_pending_sales_handover_transfer() TO service_role;

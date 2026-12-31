-- Keep every seller parcel hold locked until 24 hours after the final parcel in the order is delivered.
CREATE OR REPLACE FUNCTION public.align_seller_wallet_holds_to_order_delivery()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_delivered_at timestamptz;
BEGIN
  IF NEW.status = 'delivered' AND OLD.status IS DISTINCT FROM NEW.status THEN
    SELECT max(s.delivered_at)
      INTO v_delivered_at
    FROM public.shiprocket_shipments s
    WHERE s.order_id = NEW.id;

    v_delivered_at := coalesce(v_delivered_at, now());

    UPDATE public.seller_wallet_holds
       SET delivered_at = v_delivered_at,
           release_at = v_delivered_at + interval '24 hours',
           updated_at = now()
     WHERE order_id = NEW.id
       AND status = 'held';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_align_seller_wallet_holds_to_order_delivery ON public.orders;
CREATE TRIGGER trg_align_seller_wallet_holds_to_order_delivery
AFTER UPDATE OF status ON public.orders
FOR EACH ROW
WHEN (NEW.status = 'delivered' AND OLD.status IS DISTINCT FROM NEW.status)
EXECUTE FUNCTION public.align_seller_wallet_holds_to_order_delivery();

-- Backfill already-delivered multi-parcel orders so no hold releases before the
-- final parcel's 24-hour customer refund window has elapsed.
WITH final_delivery AS (
  SELECT s.order_id, max(s.delivered_at) AS delivered_at
  FROM public.shiprocket_shipments s
  JOIN public.orders o ON o.id = s.order_id
  WHERE o.status = 'delivered'
    AND s.delivered_at IS NOT NULL
  GROUP BY s.order_id
)
UPDATE public.seller_wallet_holds h
   SET delivered_at = GREATEST(coalesce(h.delivered_at, d.delivered_at), d.delivered_at),
       release_at = GREATEST(coalesce(h.release_at, d.delivered_at + interval '24 hours'),
                             d.delivered_at + interval '24 hours'),
       updated_at = now()
  FROM final_delivery d
 WHERE h.order_id = d.order_id
   AND h.status = 'held';

CREATE OR REPLACE FUNCTION public.release_expired_seller_wallet_holds()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
 h record;
 w public.seller_wallets%rowtype;
 v_remaining_hold numeric(12,2);
 v_recovery numeric(12,2);
 v_credit numeric(12,2);
 v_tx uuid;
 v_count integer:=0;
BEGIN
 FOR h IN
   SELECT sh.*
   FROM public.seller_wallet_holds sh
   JOIN public.orders o ON o.id = sh.order_id
   WHERE sh.status = 'held'
     AND sh.release_at <= now()
     AND o.status = 'delivered'
   ORDER BY sh.release_at
   FOR UPDATE OF sh SKIP LOCKED
 LOOP
   INSERT INTO public.seller_wallets(seller_id)
   VALUES(h.seller_id)
   ON CONFLICT(seller_id) DO NOTHING;

   SELECT * INTO w
   FROM public.seller_wallets
   WHERE seller_id = h.seller_id
   FOR UPDATE;

   IF h.delivery_payer = 'seller' AND coalesce(h.delivery_charge,0) > 0 THEN
     INSERT INTO public.seller_wallet_transactions(
       seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key
     )
     VALUES(
       h.seller_id,w.id,h.shipment_id,h.order_id,'debit',h.delivery_charge,
       'Outbound Delivery Charge','hold:'||h.id::text||':delivery-debit'
     )
     ON CONFLICT(reference_key) DO NOTHING
     RETURNING id INTO v_tx;

     IF v_tx IS NOT NULL THEN
       UPDATE public.seller_wallets
       SET hold_balance = hold_balance - h.delivery_charge, updated_at = now()
       WHERE id = w.id;

       UPDATE public.seller_wallet_holds
       SET hold_debits = coalesce(hold_debits,0) + h.delivery_charge, updated_at = now()
       WHERE id = h.id;

       h.hold_debits := coalesce(h.hold_debits,0) + h.delivery_charge;
     END IF;
   END IF;

   v_remaining_hold := greatest(0,h.gross_sale-coalesce(h.hold_debits,0));
   v_recovery := least(v_remaining_hold,greatest(0,v_remaining_hold-w.hold_balance));
   v_credit := v_remaining_hold-v_recovery;

   IF v_recovery > 0 THEN
     INSERT INTO public.seller_wallet_transactions(
       seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key
     )
     VALUES(
       h.seller_id,w.id,h.shipment_id,h.order_id,'debit',v_recovery,
       'Recovery Of Previous Negative Hold Balance','hold:'||h.id::text||':negative-balance-recovery'
     )
     ON CONFLICT(reference_key) DO NOTHING;
   END IF;

   IF v_credit > 0 THEN
     INSERT INTO public.seller_wallet_transactions(
       seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key
     )
     VALUES(
       h.seller_id,w.id,h.shipment_id,h.order_id,'credit',v_credit,
       'Released Product Sale','hold:'||h.id::text||':sale-release'
     )
     ON CONFLICT(reference_key) DO NOTHING;
   END IF;

   UPDATE public.seller_wallets
   SET balance = balance + v_credit,
       hold_balance = hold_balance - v_remaining_hold + v_recovery,
       updated_at = now()
   WHERE id = w.id;

   UPDATE public.seller_wallet_holds
   SET status = 'released', updated_at = now()
   WHERE id = h.id AND status = 'held';

   UPDATE public.shiprocket_shipments
   SET settlement_status = CASE
         WHEN delivery_charge_source IN ('checkout_quote_estimate','booking_rate_estimate')
           THEN 'pending_charge'
         ELSE 'settled'
       END,
       updated_at = now()
   WHERE id = h.shipment_id;

   v_count := v_count + 1;
 END LOOP;

 RETURN v_count;
END;
$function$;

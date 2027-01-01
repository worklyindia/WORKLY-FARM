-- Keep order refund requests in a distinct requested state until every seller's
-- reverse parcel has been handed to the courier. The webhook moves it to
-- picked_up before invoking the Razorpay refund endpoint.
CREATE OR REPLACE FUNCTION public.request_order_refund(p_order_id uuid, p_reason text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_user uuid := auth.uid();
  v_order public.orders%rowtype;
  v_delivery timestamptz;
  v_id uuid;
  v_payment public.payment_transactions%rowtype;
BEGIN
  IF v_user IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  SELECT * INTO v_order FROM public.orders
  WHERE id=p_order_id AND customer_id=v_user FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Order not found'; END IF;
  IF v_order.status<>'delivered' THEN RAISE EXCEPTION 'Refund is available only after delivery'; END IF;
  SELECT max(delivered_at) INTO v_delivery
  FROM public.shiprocket_shipments WHERE order_id=p_order_id;
  IF v_delivery IS NULL OR now()>v_delivery+interval '24 hours' THEN
    RAISE EXCEPTION 'The 24-hour refund window has expired';
  END IF;
  IF lower(coalesce(v_order.payment_method,''))<>'razorpay'
     OR lower(coalesce(v_order.payment_status,'')) NOT IN ('paid','captured','completed','success') THEN
    RAISE EXCEPTION 'Automatic refund is available only for completed Razorpay payments. Contact Workly Support for COD or other payment methods.';
  END IF;
  SELECT * INTO v_payment FROM public.payment_transactions
  WHERE order_id=p_order_id AND customer_id=v_user AND provider='razorpay'
    AND status IN ('captured','partially_refunded') AND provider_payment_id IS NOT NULL
  ORDER BY created_at DESC LIMIT 1;
  IF NOT FOUND THEN RAISE EXCEPTION 'Captured Razorpay payment was not found'; END IF;
  IF EXISTS(SELECT 1 FROM public.order_refund_requests WHERE order_id=p_order_id) THEN
    RAISE EXCEPTION 'A refund request already exists for this order';
  END IF;
  IF length(btrim(coalesce(p_reason,'')))<5 THEN RAISE EXCEPTION 'Please enter a refund reason'; END IF;
  INSERT INTO public.order_refund_requests(order_id,customer_id,reason,requested_amount,status)
  VALUES(p_order_id,v_user,btrim(p_reason),
    coalesce(v_order.total_amount,v_order.subtotal+coalesce(v_order.delivery_fee,0)),
    'requested')
  RETURNING id INTO v_id;
  UPDATE public.seller_wallet_holds SET status='refund_requested',updated_at=now()
  WHERE order_id=p_order_id AND status='held';
  RETURN v_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.request_order_refund(uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.request_order_refund(uuid,text) TO authenticated;

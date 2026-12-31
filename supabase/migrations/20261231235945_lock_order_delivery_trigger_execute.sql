-- The order-delivery alignment routine is trigger-only; prevent direct client invocation.
REVOKE ALL ON FUNCTION public.align_seller_wallet_holds_to_order_delivery() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.align_seller_wallet_holds_to_order_delivery() FROM anon;
REVOKE ALL ON FUNCTION public.align_seller_wallet_holds_to_order_delivery() FROM authenticated;
GRANT EXECUTE ON FUNCTION public.align_seller_wallet_holds_to_order_delivery() TO service_role;

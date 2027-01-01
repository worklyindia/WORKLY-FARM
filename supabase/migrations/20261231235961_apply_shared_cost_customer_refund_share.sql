create or replace function public.request_order_refund(p_order_id uuid, p_reason text)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_user uuid := auth.uid();
  v_order public.orders%rowtype;
  v_delivery timestamptz;
  v_id uuid;
  v_payment public.payment_transactions%rowtype;
  v_product_amount numeric;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  select * into v_order from public.orders
  where id=p_order_id and customer_id=v_user for update;
  if not found then raise exception 'Order not found'; end if;
  if v_order.status<>'delivered' then raise exception 'Refund is available only after delivery'; end if;
  select max(delivered_at) into v_delivery
  from public.shiprocket_shipments where order_id=p_order_id;
  if v_delivery is null or now()>v_delivery+interval '24 hours' then
    raise exception 'The 24-hour refund window has expired';
  end if;
  if lower(coalesce(v_order.payment_method,''))<>'razorpay'
     or lower(coalesce(v_order.payment_status,'')) not in ('paid','captured','completed','success') then
    raise exception 'Automatic refund is available only for completed Razorpay payments. Contact Workly Support for COD or other payment methods.';
  end if;
  select * into v_payment from public.payment_transactions
  where order_id=p_order_id and customer_id=v_user and provider='razorpay'
    and status in ('captured','partially_refunded') and provider_payment_id is not null
  order by created_at desc limit 1;
  if not found then raise exception 'Captured Razorpay payment was not found'; end if;
  if exists(select 1 from public.order_refund_requests where order_id=p_order_id) then
    raise exception 'A refund request already exists for this order';
  end if;
  if length(btrim(coalesce(p_reason,'')))<5 then raise exception 'Please enter a refund reason'; end if;
  v_product_amount:=greatest(
    0,
    coalesce(v_order.total_amount,v_order.subtotal+coalesce(v_order.delivery_fee,0))
      -coalesce(v_order.delivery_fee,0)
  );
  -- The final refund charge is unknown until the reverse courier charge is confirmed.
  -- Store the product amount as a provisional ceiling; Razorpay refund is calculated
  -- later from the confirmed reverse charge and the then-current Shared Cost split.
  insert into public.order_refund_requests(order_id,customer_id,reason,requested_amount,status)
  values(p_order_id,v_user,btrim(p_reason),v_product_amount,'requested')
  returning id into v_id;
  update public.seller_wallet_holds set status='refund_requested',updated_at=now()
  where order_id=p_order_id and status='held';
  return v_id;
end;
$function$;
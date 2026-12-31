-- Idempotent customer order placement with per-user and per-IP throttling.
-- The Edge Function authenticates the caller and invokes these service-role-only RPCs.
create table if not exists public.order_idempotency_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  idempotency_key uuid not null,
  request_hash text not null check (request_hash ~ '^[0-9a-f]{32}$'),
  response jsonb,
  created_at timestamptz not null default now(),
  completed_at timestamptz,
  constraint order_idempotency_requests_user_key unique (user_id, idempotency_key)
);

alter table public.order_idempotency_requests enable row level security;
revoke all on public.order_idempotency_requests from anon, authenticated;
grant select, insert, update, delete on public.order_idempotency_requests to service_role;

-- Legacy order RPCs do not accept an idempotency key. Prevent older direct
-- clients from bypassing the new guarded endpoint.
revoke all on function public.place_order_from_cart(jsonb) from public, anon, authenticated;
revoke all on function public.place_order_from_cart_with_method(jsonb, text) from public, anon, authenticated;

-- Remove the old directly callable signature so checkout cannot bypass the
-- authenticated Edge Function and its per-user / per-IP rate limits.
drop function if exists public.place_order_from_cart_with_delivery(jsonb, text, jsonb);

create or replace function public.place_order_from_cart_with_delivery(
  p_user_id uuid,
  p_delivery_address jsonb,
  p_payment_method text,
  p_delivery_quote jsonb,
  p_idempotency_key uuid,
  p_ip_subject_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := p_user_id;
  v_order uuid;
  v_subtotal numeric(12,2);
  v_delivery numeric(12,2);
  v_quote public.delivery_quotes%rowtype;
  v_cart jsonb;
  v_stock_details text;
  v_request_hash text;
  v_existing_hash text;
  v_existing_response jsonb;
  v_user_allowed boolean;
  v_user_retry integer := 0;
  v_ip_allowed boolean := true;
  v_ip_retry integer := 0;
  v_response jsonb;
begin
  if v_user is null or p_idempotency_key is null then
    raise exception 'Authenticated user and idempotency key are required';
  end if;

  v_request_hash := md5(jsonb_build_object(
    'delivery_address', p_delivery_address,
    'payment_method', p_payment_method,
    'delivery_quote', p_delivery_quote
  )::text);

  insert into public.order_idempotency_requests(user_id, idempotency_key, request_hash)
  values (v_user, p_idempotency_key, v_request_hash)
  on conflict (user_id, idempotency_key) do nothing;

  if not found then
    select request_hash, response
      into v_existing_hash, v_existing_response
    from public.order_idempotency_requests
    where user_id = v_user and idempotency_key = p_idempotency_key
    for update;

    if v_existing_hash is distinct from v_request_hash then
      return jsonb_build_object(
        'status', 409,
        'body', jsonb_build_object('error', 'This idempotency key was already used for a different order request.')
      );
    end if;

    if v_existing_response is null then
      return jsonb_build_object(
        'status', 409,
        'body', jsonb_build_object('error', 'This order request is still processing. Retry with the same key.')
      );
    end if;

    return v_existing_response;
  end if;

  -- Duplicate requests with the same key are replayed above and do not consume
  -- rate-limit quota. New actions are limited to 10 per user and 120 per IP/min.
  select allowed, retry_after_seconds
    into v_user_allowed, v_user_retry
  from public.consume_api_rate_limit(v_user, 'place-order-user', 10, 60);

  if p_ip_subject_id is not null then
    select allowed, retry_after_seconds
      into v_ip_allowed, v_ip_retry
    from public.consume_api_rate_limit(p_ip_subject_id, 'place-order-ip', 120, 60);
  end if;

  if not coalesce(v_user_allowed, false) or not coalesce(v_ip_allowed, false) then
    delete from public.order_idempotency_requests
    where user_id = v_user and idempotency_key = p_idempotency_key;

    return jsonb_build_object(
      'status', 429,
      'body', jsonb_build_object(
        'error', 'Too many order requests. Please wait before trying again.',
        'retry_after_seconds', greatest(coalesce(v_user_retry, 0), coalesce(v_ip_retry, 0), 1)
      )
    );
  end if;

  if p_payment_method not in ('cod', 'razorpay') then
    raise exception 'Unsupported payment method';
  end if;
  if p_payment_method = 'cod' and public.customer_cod_restricted(v_user) then
    raise exception 'Cash On Delivery Is Temporarily Unavailable After Repeated Verified Delivery Failures. Complete 3 Successful Deliveries To Restore COD.';
  end if;
  if p_delivery_address is null or jsonb_typeof(p_delivery_address) <> 'object'
    or coalesce(p_delivery_address->>'name', '') = ''
    or coalesce(p_delivery_address->>'phone', '') = ''
    or coalesce(p_delivery_address->>'address', '') = ''
    or coalesce(p_delivery_address->>'pincode', '') = '' then
    raise exception 'Complete delivery name, phone, address and pincode';
  end if;
  if p_delivery_quote is null or jsonb_typeof(p_delivery_quote) <> 'object'
    or coalesce(p_delivery_quote->>'quote_id', '') = '' then
    raise exception 'A valid live delivery quote is required';
  end if;

  select * into v_quote
  from public.delivery_quotes
  where id = (p_delivery_quote->>'quote_id')::uuid
    and customer_id = v_user and used_at is null and expires_at > now()
  for update;
  if not found then
    raise exception 'Delivery quote expired or invalid. Refresh delivery rates.';
  end if;
  if v_quote.quote is distinct from (p_delivery_quote - 'quote_id' - 'expires_at') then
    raise exception 'Delivery quote details do not match the verified quote.';
  end if;
  if v_quote.quote->>'delivery_pincode' is distinct from p_delivery_address->>'pincode'
    or v_quote.quote->>'payment_method' is distinct from p_payment_method then
    raise exception 'Delivery quote does not match the selected address or payment method.';
  end if;

  perform c.id from public.cart_items c
  where c.user_id = v_user order by c.id for update;
  perform p.id from public.products p
  join public.cart_items c on c.product_id = p.id
  where c.user_id = v_user order by p.id for update of p;

  if not exists (select 1 from public.cart_items c where c.user_id = v_user) then
    raise exception 'Cart is empty';
  end if;
  if exists (
    select 1 from public.cart_items c join public.products p on p.id = c.product_id
    where c.user_id = v_user and public.seller_order_intake_restricted(p.seller_id)
  ) then
    raise exception 'One or more sellers are temporarily unable to accept new orders while completing verified performance recovery.';
  end if;

  select string_agg(
    format('%s (Available: %s, In Cart: %s, Status: %s)',
      coalesce(p.name, 'Product'), coalesce(p.available_quantity, 0), c.quantity, coalesce(p.status, 'Unknown')),
    '; ' order by p.name
  )
  into v_stock_details
  from public.cart_items c join public.products p on p.id = c.product_id
  where c.user_id = v_user
    and (p.status is distinct from 'active' or coalesce(p.available_quantity, 0) < c.quantity);
  if v_stock_details is not null then
    raise exception 'Product stock changed. %', v_stock_details;
  end if;

  select coalesce(
    jsonb_agg(jsonb_build_object('product_id', c.product_id, 'quantity', c.quantity) order by c.product_id),
    '[]'::jsonb
  )
  into v_cart
  from public.cart_items c where c.user_id = v_user;
  if v_cart is distinct from coalesce(v_quote.quote->'cart_items', '[]'::jsonb) then
    raise exception 'Cart changed after delivery quote. Refresh delivery rates.';
  end if;

  select sum(c.quantity * p.price * (1 - least(greatest(coalesce(p.discount_percent, 0), 0), 100) / 100.0))
    into v_subtotal
  from public.cart_items c join public.products p on p.id = c.product_id
  where c.user_id = v_user;

  v_delivery := round((v_quote.quote->>'customer_delivery_fee')::numeric, 2);
  insert into public.orders(
    customer_id, status, subtotal, delivery_fee, total_amount, delivery_quote,
    delivery_address, payment_method, payment_status
  )
  values (
    v_user, 'pending', v_subtotal, v_delivery, v_subtotal + v_delivery,
    v_quote.quote, p_delivery_address, p_payment_method, 'pending'
  )
  returning id into v_order;

  update public.delivery_quotes set used_at = now() where id = v_quote.id;

  insert into public.order_items(order_id, product_id, seller_id, quantity, unit_price)
  select v_order, p.id, p.seller_id, c.quantity,
    round(p.price * (1 - least(greatest(coalesce(p.discount_percent, 0), 0), 100) / 100.0), 2)
  from public.cart_items c join public.products p on p.id = c.product_id
  where c.user_id = v_user;

  -- Product row locks above serialize competing buyers; this decrement and the
  -- preceding stock validation remain in the same database transaction.
  update public.products p
  set available_quantity = p.available_quantity - c.quantity, updated_at = now()
  from public.cart_items c
  where c.user_id = v_user and c.product_id = p.id;

  delete from public.cart_items where user_id = v_user;

  v_response := jsonb_build_object(
    'status', 200,
    'body', jsonb_build_object('order_id', v_order, 'payment_method', p_payment_method)
  );
  update public.order_idempotency_requests
  set response = v_response, completed_at = now()
  where user_id = v_user and idempotency_key = p_idempotency_key;

  return v_response;
end;
$function$;

create or replace function public.get_order_creation_result(
  p_user_id uuid,
  p_idempotency_key uuid
)
returns jsonb
language sql
security definer
set search_path = ''
as $function$
  select response
  from public.order_idempotency_requests
  where user_id = p_user_id and idempotency_key = p_idempotency_key
  limit 1;
$function$;

revoke all on function public.place_order_from_cart_with_delivery(uuid, jsonb, text, jsonb, uuid, uuid) from public, anon, authenticated;
grant execute on function public.place_order_from_cart_with_delivery(uuid, jsonb, text, jsonb, uuid, uuid) to service_role;
revoke all on function public.get_order_creation_result(uuid, uuid) from public, anon, authenticated;
grant execute on function public.get_order_creation_result(uuid, uuid) to service_role;

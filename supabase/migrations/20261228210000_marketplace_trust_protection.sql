-- Verified marketplace trust events. Only an administrator can add an event;
-- checkout enforcement and recovery are evaluated automatically from this ledger.
create table if not exists public.marketplace_trust_events (
  id uuid primary key default gen_random_uuid(),
  subject_type text not null check (subject_type in ('customer','seller')),
  subject_id uuid not null,
  order_id uuid not null references public.orders(id) on delete restrict,
  event_code text not null check (event_code in (
    'customer_cod_refusal','customer_unavailable',
    'seller_wrong_item','seller_quality_failure','seller_no_dispatch'
  )),
  reason text not null check (length(trim(reason)) between 8 and 1000),
  evidence_ref text not null check (length(trim(evidence_ref)) between 3 and 500),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  unique(subject_type, order_id, event_code),
  check (
    (subject_type='customer' and event_code in ('customer_cod_refusal','customer_unavailable'))
    or
    (subject_type='seller' and event_code in ('seller_wrong_item','seller_quality_failure','seller_no_dispatch'))
  )
);

alter table public.marketplace_trust_events enable row level security;
revoke all on public.marketplace_trust_events from anon, authenticated;

create or replace function public.admin_record_marketplace_trust_event(
  p_subject_type text,
  p_subject_id uuid,
  p_order_id uuid,
  p_event_code text,
  p_reason text,
  p_evidence_ref text
) returns uuid
language plpgsql security definer set search_path=''
as $$
declare v_id uuid;
begin
  if auth.uid() is null or not exists (
    select 1 from public.profiles where id=auth.uid() and role='admin'
  ) then raise exception 'Admin access required'; end if;

  if p_subject_type not in ('customer','seller') or p_subject_id is null or p_order_id is null
    or p_event_code is null or p_reason is null or length(trim(p_reason))<8
    or p_evidence_ref is null or length(trim(p_evidence_ref))<3 then
    raise exception 'Complete verified event details and evidence reference are required';
  end if;

  if p_subject_type='customer' then
    if p_event_code not in ('customer_cod_refusal','customer_unavailable') then
      raise exception 'Invalid customer event code';
    end if;
    if not exists(select 1 from public.orders where id=p_order_id
      and customer_id=p_subject_id and payment_method='cod') then
      raise exception 'Customer event must reference their COD order';
    end if;
  else
    if p_event_code not in ('seller_wrong_item','seller_quality_failure','seller_no_dispatch') then
      raise exception 'Invalid seller event code';
    end if;
    if not exists(select 1 from public.order_items where order_id=p_order_id and seller_id=p_subject_id) then
      raise exception 'Seller event must reference an order containing that seller';
    end if;
  end if;

  insert into public.marketplace_trust_events(subject_type,subject_id,order_id,event_code,reason,evidence_ref,created_by)
  values(p_subject_type,p_subject_id,p_order_id,p_event_code,trim(p_reason),trim(p_evidence_ref),auth.uid())
  on conflict(subject_type,order_id,event_code) do nothing
  returning id into v_id;

  if v_id is null then
    select id into v_id from public.marketplace_trust_events
    where subject_type=p_subject_type and order_id=p_order_id and event_code=p_event_code;
  end if;
  return v_id;
end;
$$;
revoke all on function public.admin_record_marketplace_trust_event(text,uuid,uuid,text,text,text) from public, anon;
grant execute on function public.admin_record_marketplace_trust_event(text,uuid,uuid,text,text,text) to authenticated;

create or replace function public.customer_cod_restricted(p_customer_id uuid)
returns boolean
language plpgsql stable security definer set search_path=''
as $$
declare v_last_failure timestamptz; v_failures integer; v_recovered integer;
begin
  select max(created_at),count(*)::int into v_last_failure,v_failures
  from public.marketplace_trust_events
  where subject_type='customer' and subject_id=p_customer_id
    and event_code in ('customer_cod_refusal','customer_unavailable')
    and created_at>=now()-interval '90 days';
  if v_failures<3 or v_last_failure is null then return false; end if;
  select count(distinct o.id)::int into v_recovered
  from public.orders o
  where o.customer_id=p_customer_id and o.payment_method='cod'
    and o.status='delivered' and o.created_at>v_last_failure;
  return v_recovered<3;
end;
$$;
revoke all on function public.customer_cod_restricted(uuid) from public, anon, authenticated;

create or replace function public.seller_order_intake_restricted(p_seller_id uuid)
returns boolean
language plpgsql stable security definer set search_path=''
as $$
declare v_last_event timestamptz; v_events integer; v_recovered integer;
begin
  select max(created_at),count(*)::int into v_last_event,v_events
  from public.marketplace_trust_events
  where subject_type='seller' and subject_id=p_seller_id
    and event_code in ('seller_wrong_item','seller_quality_failure','seller_no_dispatch')
    and created_at>=now()-interval '90 days';
  if v_events<3 or v_last_event is null then return false; end if;
  select count(distinct o.id)::int into v_recovered
  from public.orders o join public.order_items oi on oi.order_id=o.id
  where oi.seller_id=p_seller_id and o.status='delivered' and o.created_at>v_last_event;
  return v_recovered<5;
end;
$$;
revoke all on function public.seller_order_intake_restricted(uuid) from public, anon, authenticated;

create or replace function public.get_customer_protection_status(p_customer_id uuid default auth.uid())
returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid(); v_last timestamptz; v_failures integer:=0; v_recovered integer:=0; v_restricted boolean:=false;
begin
  if v_uid is null or p_customer_id is distinct from v_uid then raise exception 'You can view only your own protection status'; end if;
  select max(created_at),count(*)::int into v_last,v_failures
  from public.marketplace_trust_events
  where subject_type='customer' and subject_id=v_uid
    and event_code in ('customer_cod_refusal','customer_unavailable')
    and created_at>=now()-interval '90 days';
  if v_last is not null then
    select count(distinct id)::int into v_recovered from public.orders
    where customer_id=v_uid and payment_method='cod' and status='delivered' and created_at>v_last;
  end if;
  v_restricted:=v_failures>=3 and v_recovered<3;
  return jsonb_build_object('cod_restricted',v_restricted,'verified_failures_90d',v_failures,
    'successful_deliveries_after_last_event',v_recovered,'recovery_deliveries_required',3,
    'review_window_days',90,'last_verified_event_at',v_last);
end;
$$;
revoke all on function public.get_customer_protection_status(uuid) from public;
grant execute on function public.get_customer_protection_status(uuid) to authenticated;

create or replace function public.get_seller_protection_status(p_seller_id uuid)
returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid(); v_seller uuid; v_last timestamptz; v_events integer:=0; v_recovered integer:=0; v_restricted boolean:=false;
begin
  select id into v_seller from public.seller_profiles where id=p_seller_id and user_id=v_uid;
  if v_uid is null or v_seller is null then raise exception 'You can view only your own seller protection status'; end if;
  select max(created_at),count(*)::int into v_last,v_events
  from public.marketplace_trust_events
  where subject_type='seller' and subject_id=p_seller_id
    and event_code in ('seller_wrong_item','seller_quality_failure','seller_no_dispatch')
    and created_at>=now()-interval '90 days';
  if v_last is not null then
    select count(distinct o.id)::int into v_recovered
    from public.orders o join public.order_items oi on oi.order_id=o.id
    where oi.seller_id=p_seller_id and o.status='delivered' and o.created_at>v_last;
  end if;
  v_restricted:=v_events>=3 and v_recovered<5;
  return jsonb_build_object('new_order_intake_restricted',v_restricted,'verified_events_90d',v_events,
    'successful_deliveries_after_last_event',v_recovered,'recovery_deliveries_required',5,
    'review_window_days',90,'last_verified_event_at',v_last);
end;
$$;
revoke all on function public.get_seller_protection_status(uuid) from public;
grant execute on function public.get_seller_protection_status(uuid) to authenticated;

-- Checkout guard: valid refunds, cancellations, courier issues, and seller/customer claims
-- do not create events. Only the admin-verified event ledger can activate these limits.
create or replace function public.place_order_from_cart_with_delivery(
  p_delivery_address jsonb, p_payment_method text, p_delivery_quote jsonb
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_user uuid:=auth.uid(); v_order uuid; v_subtotal numeric(12,2); v_delivery numeric(12,2);
 v_quote public.delivery_quotes%rowtype; v_cart jsonb;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if p_payment_method not in ('cod','razorpay') then raise exception 'Unsupported payment method'; end if;
 if p_payment_method='cod' and public.customer_cod_restricted(v_user) then
   raise exception 'Cash On Delivery Is Temporarily Unavailable After Repeated Verified Delivery Failures. Complete 3 Successful Deliveries To Restore COD.';
 end if;
 if p_delivery_address is null or jsonb_typeof(p_delivery_address)<>'object'
   or coalesce(p_delivery_address->>'name','')='' or coalesce(p_delivery_address->>'phone','')=''
   or coalesce(p_delivery_address->>'address','')='' or coalesce(p_delivery_address->>'pincode','')='' then
   raise exception 'Complete delivery name, phone, address and pincode';
 end if;
 if p_delivery_quote is null or jsonb_typeof(p_delivery_quote)<>'object'
   or coalesce(p_delivery_quote->>'quote_id','')='' then raise exception 'A valid live delivery quote is required'; end if;
 select * into v_quote from public.delivery_quotes
 where id=(p_delivery_quote->>'quote_id')::uuid and customer_id=v_user and used_at is null and expires_at>now()
 for update;
 if not found then raise exception 'Delivery quote expired or invalid. Refresh delivery rates.'; end if;
 if v_quote.quote is distinct from (p_delivery_quote-'quote_id'-'expires_at') then
   raise exception 'Delivery quote details do not match the verified quote.'; end if;
 if v_quote.quote->>'delivery_pincode' is distinct from p_delivery_address->>'pincode'
   or v_quote.quote->>'payment_method' is distinct from p_payment_method then
   raise exception 'Delivery quote does not match the selected address or payment method.'; end if;
 perform c.id from public.cart_items c where c.user_id=v_user order by c.id for update;
 perform p.id from public.products p join public.cart_items c on c.product_id=p.id where c.user_id=v_user order by p.id for update of p;
 if not exists(select 1 from public.cart_items c where c.user_id=v_user) then raise exception 'Cart is empty'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('product_id',c.product_id,'quantity',c.quantity) order by c.product_id),'[]'::jsonb)
 into v_cart from public.cart_items c where c.user_id=v_user;
 if v_cart is distinct from coalesce(v_quote.quote->'cart_items','[]'::jsonb) then
   raise exception 'Cart changed after delivery quote. Refresh delivery rates.'; end if;
 if exists(select 1 from public.cart_items c join public.products p on p.id=c.product_id
   where c.user_id=v_user and (p.status<>'active' or p.available_quantity<c.quantity)) then
   raise exception 'One or more products are unavailable or out of stock'; end if;
 if exists(select 1 from public.cart_items c join public.products p on p.id=c.product_id
   where c.user_id=v_user and public.seller_order_intake_restricted(p.seller_id)) then
   raise exception 'One or more sellers are temporarily unable to accept new orders while completing verified performance recovery.'; end if;
 select sum(c.quantity*p.price) into v_subtotal from public.cart_items c join public.products p on p.id=c.product_id where c.user_id=v_user;
 v_delivery:=round((v_quote.quote->>'customer_delivery_fee')::numeric,2);
 insert into public.orders(customer_id,status,subtotal,delivery_fee,total_amount,delivery_quote,delivery_address,payment_method,payment_status)
 values(v_user,'pending',v_subtotal,v_delivery,v_subtotal+v_delivery,v_quote.quote,p_delivery_address,p_payment_method,'pending')
 returning id into v_order;
 update public.delivery_quotes set used_at=now() where id=v_quote.id;
 insert into public.order_items(order_id,product_id,seller_id,quantity,unit_price)
 select v_order,p.id,p.seller_id,c.quantity,p.price from public.cart_items c join public.products p on p.id=c.product_id where c.user_id=v_user;
 update public.products p set available_quantity=p.available_quantity-c.quantity,updated_at=now()
 from public.cart_items c where c.user_id=v_user and c.product_id=p.id;
 delete from public.cart_items where user_id=v_user;
 return v_order;
end; $function$;

revoke all on function public.place_order_from_cart_with_delivery(jsonb,text,jsonb) from public;
grant execute on function public.place_order_from_cart_with_delivery(jsonb,text,jsonb) to authenticated;

-- Close legacy order-placement paths too, so older clients cannot bypass protection.
create or replace function public.place_order_from_cart(p_delivery_address jsonb)
returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_user uuid:=auth.uid(); v_order uuid; v_subtotal numeric(12,2);
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if public.customer_cod_restricted(v_user) then
   raise exception 'Cash On Delivery Is Temporarily Unavailable After Repeated Verified Delivery Failures. Complete 3 Successful Deliveries To Restore COD.';
 end if;
 if p_delivery_address is null or jsonb_typeof(p_delivery_address)<>'object'
   or coalesce(p_delivery_address->>'name','')='' or coalesce(p_delivery_address->>'phone','')=''
   or coalesce(p_delivery_address->>'address','')='' or coalesce(p_delivery_address->>'pincode','')='' then
   raise exception 'Complete delivery name, phone, address and pincode'; end if;
 perform c.id from public.cart_items c where c.user_id=v_user order by c.id for update;
 perform p.id from public.products p join public.cart_items c on c.product_id=p.id where c.user_id=v_user order by p.id for update of p;
 if not exists(select 1 from public.cart_items c where c.user_id=v_user) then raise exception 'Cart is empty'; end if;
 if exists(select 1 from public.cart_items c join public.products p on p.id=c.product_id
   where c.user_id=v_user and (p.status<>'active' or p.available_quantity<c.quantity)) then
   raise exception 'One or more products are unavailable or out of stock'; end if;
 if exists(select 1 from public.cart_items c join public.products p on p.id=c.product_id
   where c.user_id=v_user and public.seller_order_intake_restricted(p.seller_id)) then
   raise exception 'One or more sellers are temporarily unable to accept new orders while completing verified performance recovery.'; end if;
 select sum(c.quantity*p.price) into v_subtotal from public.cart_items c join public.products p on p.id=c.product_id where c.user_id=v_user;
 insert into public.orders(customer_id,status,subtotal,delivery_address,payment_method,payment_status)
 values(v_user,'pending',v_subtotal,p_delivery_address,'cod','pending') returning id into v_order;
 insert into public.order_items(order_id,product_id,seller_id,quantity,unit_price)
 select v_order,p.id,p.seller_id,c.quantity,p.price from public.cart_items c join public.products p on p.id=c.product_id where c.user_id=v_user;
 update public.products p set available_quantity=p.available_quantity-c.quantity,updated_at=now()
 from public.cart_items c where c.user_id=v_user and c.product_id=p.id;
 delete from public.cart_items where user_id=v_user;
 return v_order;
end; $function$;

create or replace function public.place_order_from_cart_with_method(p_delivery_address jsonb,p_payment_method text)
returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_user uuid:=auth.uid(); v_order uuid; v_subtotal numeric(12,2);
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if p_payment_method not in ('cod','razorpay') then raise exception 'Unsupported payment method'; end if;
 if p_payment_method='cod' and public.customer_cod_restricted(v_user) then
   raise exception 'Cash On Delivery Is Temporarily Unavailable After Repeated Verified Delivery Failures. Complete 3 Successful Deliveries To Restore COD.';
 end if;
 if p_delivery_address is null or jsonb_typeof(p_delivery_address)<>'object'
   or coalesce(p_delivery_address->>'name','')='' or coalesce(p_delivery_address->>'phone','')=''
   or coalesce(p_delivery_address->>'address','')='' or coalesce(p_delivery_address->>'pincode','')='' then
   raise exception 'Complete delivery name, phone, address and pincode'; end if;
 perform c.id from public.cart_items c where c.user_id=v_user order by c.id for update;
 perform p.id from public.products p join public.cart_items c on c.product_id=p.id where c.user_id=v_user order by p.id for update of p;
 if not exists(select 1 from public.cart_items c where c.user_id=v_user) then raise exception 'Cart is empty'; end if;
 if exists(select 1 from public.cart_items c join public.products p on p.id=c.product_id
   where c.user_id=v_user and (p.status<>'active' or p.available_quantity<c.quantity)) then
   raise exception 'One or more products are unavailable or out of stock'; end if;
 if exists(select 1 from public.cart_items c join public.products p on p.id=c.product_id
   where c.user_id=v_user and public.seller_order_intake_restricted(p.seller_id)) then
   raise exception 'One or more sellers are temporarily unable to accept new orders while completing verified performance recovery.'; end if;
 select sum(c.quantity*p.price) into v_subtotal from public.cart_items c join public.products p on p.id=c.product_id where c.user_id=v_user;
 insert into public.orders(customer_id,status,subtotal,delivery_address,payment_method,payment_status)
 values(v_user,'pending',v_subtotal,p_delivery_address,p_payment_method,'pending') returning id into v_order;
 insert into public.order_items(order_id,product_id,seller_id,quantity,unit_price)
 select v_order,p.id,p.seller_id,c.quantity,p.price from public.cart_items c join public.products p on p.id=c.product_id where c.user_id=v_user;
 update public.products p set available_quantity=p.available_quantity-c.quantity,updated_at=now()
 from public.cart_items c where c.user_id=v_user and c.product_id=p.id;
 delete from public.cart_items where user_id=v_user;
 return v_order;
end; $function$;

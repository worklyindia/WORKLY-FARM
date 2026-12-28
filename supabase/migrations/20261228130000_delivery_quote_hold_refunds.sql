-- Workly Mart: checkout delivery pricing and seller settlement holds.
alter table public.seller_profiles
  add column if not exists delivery_charge_payer text not null default 'seller'
    check (delivery_charge_payer in ('seller','customer'));

alter table public.orders
  add column if not exists delivery_fee numeric(12,2) not null default 0 check (delivery_fee >= 0),
  add column if not exists total_amount numeric(12,2),
  add column if not exists delivery_quote jsonb not null default '{}'::jsonb;

update public.orders set total_amount = subtotal + delivery_fee where total_amount is null;

alter table public.seller_wallets
  add column if not exists hold_balance numeric(12,2) not null default 0 check (hold_balance >= 0);

create table if not exists public.delivery_quotes (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id) on delete cascade,
  quote jsonb not null,
  expires_at timestamptz not null,
  used_at timestamptz,
  created_at timestamptz not null default now()
);
alter table public.delivery_quotes enable row level security;
create policy delivery_quotes_customer_read on public.delivery_quotes for select to authenticated using (customer_id=(select auth.uid()));

create table if not exists public.seller_wallet_holds (
  id uuid primary key default gen_random_uuid(),
  shipment_id uuid not null unique references public.shiprocket_shipments(id) on delete cascade,
  order_id uuid not null references public.orders(id) on delete cascade,
  seller_id uuid not null references public.seller_profiles(id) on delete restrict,
  gross_sale numeric(12,2) not null check (gross_sale > 0),
  delivery_charge numeric(12,2),
  delivery_payer text not null check (delivery_payer in ('seller','customer')),
  status text not null default 'held' check (status in ('held','refund_requested','released','refunded')),
  delivered_at timestamptz not null,
  release_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists seller_wallet_holds_release_idx
  on public.seller_wallet_holds(status, release_at);

create table if not exists public.order_refund_requests (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  customer_id uuid not null references public.profiles(id) on delete restrict,
  reason text not null,
  status text not null default 'pending' check (status in ('pending','approved','rejected','paid')),
  requested_amount numeric(12,2) not null check (requested_amount > 0),
  admin_note text,
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  unique(order_id)
);
alter table public.order_refund_requests enable row level security;
drop policy if exists order_refund_requests_customer_read on public.order_refund_requests;
create policy order_refund_requests_customer_read on public.order_refund_requests
 for select to authenticated using (customer_id = (select auth.uid()));
drop policy if exists order_refund_requests_customer_insert on public.order_refund_requests;
create policy order_refund_requests_customer_insert on public.order_refund_requests
 for insert to authenticated with check (
  customer_id = (select auth.uid())
  and exists(select 1 from public.orders o where o.id=order_id and o.customer_id=(select auth.uid())
    and o.status='delivered' and now() <= (select max(s.delivered_at) from public.shiprocket_shipments s where s.order_id=o.id) + interval '24 hours')
 );

create or replace function public.place_order_from_cart_with_delivery(
 p_delivery_address jsonb, p_payment_method text, p_delivery_quote jsonb
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_user uuid:=auth.uid(); v_order uuid; v_subtotal numeric(12,2); v_delivery numeric(12,2); v_quote public.delivery_quotes%rowtype;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if p_payment_method not in ('cod','razorpay') then raise exception 'Unsupported payment method'; end if;
 if p_delivery_address is null or jsonb_typeof(p_delivery_address)<>'object'
   or coalesce(p_delivery_address->>'name','')='' or coalesce(p_delivery_address->>'phone','')=''
   or coalesce(p_delivery_address->>'address','')='' or coalesce(p_delivery_address->>'pincode','')='' then
   raise exception 'Complete delivery name, phone, address and pincode';
 end if;
 if p_delivery_quote is null or jsonb_typeof(p_delivery_quote)<>'object'
   or coalesce(p_delivery_quote->>'quote_id','')='' or coalesce((p_delivery_quote->>'customer_delivery_fee')::numeric,-1)<0 then
   raise exception 'A valid live delivery quote is required';
 end if;
 perform c.id from public.cart_items c where c.user_id=v_user order by c.id for update;
 perform p.id from public.products p join public.cart_items c on c.product_id=p.id where c.user_id=v_user order by p.id for update of p;
 if not exists(select 1 from public.cart_items c where c.user_id=v_user) then raise exception 'Cart is empty'; end if;
 if exists(select 1 from public.cart_items c join public.products p on p.id=c.product_id
   where c.user_id=v_user and (p.status<>'active' or p.available_quantity<c.quantity)) then
   raise exception 'One or more products are unavailable or out of stock';
 end if;
 select sum(c.quantity*p.price) into v_subtotal from public.cart_items c join public.products p on p.id=c.product_id where c.user_id=v_user;
 v_delivery := round((v_quote.quote->>'customer_delivery_fee')::numeric,2);
 insert into public.orders(customer_id,status,subtotal,delivery_fee,total_amount,delivery_quote,delivery_address,payment_method,payment_status)
 values(v_user,'pending',v_subtotal,v_delivery,v_subtotal+v_delivery,p_delivery_quote,p_delivery_address,p_payment_method,'pending')
 returning id into v_order;
 insert into public.order_items(order_id,product_id,seller_id,quantity,unit_price)
 select v_order,p.id,p.seller_id,c.quantity,p.price from public.cart_items c join public.products p on p.id=c.product_id where c.user_id=v_user;
 update public.products p set available_quantity=p.available_quantity-c.quantity,updated_at=now()
 from public.cart_items c where c.user_id=v_user and c.product_id=p.id;
 delete from public.cart_items where user_id=v_user;
 return v_order;
end; $$;
revoke all on function public.place_order_from_cart_with_delivery(jsonb,text,jsonb) from public,anon;
grant execute on function public.place_order_from_cart_with_delivery(jsonb,text,jsonb) to authenticated;

create or replace function public.settle_seller_wallet_for_shipment(p_shipment_id uuid,p_delivery_charge numeric)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
 v_shipment public.shiprocket_shipments%rowtype;
 v_payer text; v_sale numeric(12,2); v_wallet public.seller_wallets%rowtype;
 v_delivered timestamptz; v_hold public.seller_wallet_holds%rowtype;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'') <> 'service_role'
   and current_user not in ('postgres','supabase_admin') then raise exception 'Service role required'; end if;
 select * into v_shipment from public.shiprocket_shipments where id=p_shipment_id for update;
 if not found then raise exception 'Shipment not found'; end if;
 if lower(coalesce(v_shipment.current_status,'')) not in ('delivered','delivery completed','successfully delivered') then raise exception 'Shipment is not delivered'; end if;
 if v_shipment.seller_id is null then raise exception 'Shipment seller is missing'; end if;
 if p_delivery_charge is not null and (p_delivery_charge<0 or p_delivery_charge>=1000000000) then raise exception 'Invalid actual delivery charge'; end if;
 select coalesce((select e.value->>'delivery_payer' from public.orders o, jsonb_array_elements(coalesce(o.delivery_quote->'rates','[]'::jsonb)) as e(value) where o.id=v_shipment.order_id and e.value->>'seller_id'=v_shipment.seller_id::text limit 1),sp.delivery_charge_payer,'seller') into v_payer from public.seller_profiles sp where sp.id=v_shipment.seller_id;
 select coalesce(sum(oi.quantity*oi.unit_price),0)::numeric(12,2) into v_sale
 from public.order_items oi where oi.order_id=v_shipment.order_id and oi.seller_id=v_shipment.seller_id;
 if v_sale<=0 then raise exception 'No seller order item amount found'; end if;
 v_delivered:=coalesce(v_shipment.delivered_at,now());
 insert into public.seller_wallets(seller_id) values(v_shipment.seller_id) on conflict(seller_id) do nothing;
 select * into v_wallet from public.seller_wallets where seller_id=v_shipment.seller_id for update;
 select * into v_hold from public.seller_wallet_holds where shipment_id=p_shipment_id for update;
 if found then
   if p_delivery_charge is not null and v_hold.delivery_charge is distinct from p_delivery_charge then
     update public.seller_wallet_holds set delivery_charge=p_delivery_charge,updated_at=now() where id=v_hold.id;
   end if;
 else
   insert into public.seller_wallet_holds(shipment_id,order_id,seller_id,gross_sale,delivery_charge,delivery_payer,status,delivered_at,release_at)
   values(p_shipment_id,v_shipment.order_id,v_shipment.seller_id,v_sale,p_delivery_charge,v_payer,'held',v_delivered,v_delivered+interval '24 hours');
 end if;
 update public.shiprocket_shipments set delivery_charge=p_delivery_charge,
   settlement_status=case when p_delivery_charge is null then 'pending_charge' else 'settled' end,
   delivered_at=v_delivered,
   settlement_error=case when p_delivery_charge is null then 'Waiting for verified final delivery charge' else null end,
   updated_at=now() where id=p_shipment_id;
 return jsonb_build_object('held',true,'seller_sale',v_sale,'delivery_payer',v_payer,'delivery_charge',p_delivery_charge,'release_at',v_delivered+interval '24 hours');
end; $$;
revoke all on function public.settle_seller_wallet_for_shipment(uuid,numeric) from public,anon,authenticated;
grant execute on function public.settle_seller_wallet_for_shipment(uuid,numeric) to service_role;

create or replace function public.release_expired_seller_wallet_holds()
returns integer language plpgsql security definer set search_path = '' as $$
declare h record; v_wallet public.seller_wallets%rowtype; v_net numeric(12,2); v_count integer:=0;
begin
 for h in select * from public.seller_wallet_holds
   where status='held' and release_at<=now() and delivery_charge is not null
   order by release_at for update skip locked
 loop
   insert into public.seller_wallets(seller_id) values(h.seller_id) on conflict(seller_id) do nothing;
   select * into v_wallet from public.seller_wallets where seller_id=h.seller_id for update;
   v_net:=h.gross_sale-case when h.delivery_payer='seller' then coalesce(h.delivery_charge,0) else 0 end;
   if v_net<0 then raise exception 'Delivery charge exceeds seller sale for hold %',h.id; end if;
   if h.delivery_payer='seller' and h.delivery_charge>0 then
     insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
     values(h.seller_id,v_wallet.id,h.shipment_id,h.order_id,'debit',h.delivery_charge,'Delivery Charge','hold:'||h.id::text||':delivery-debit')
     on conflict(reference_key) do nothing;
   end if;
   if v_net>0 then
     insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
     values(h.seller_id,v_wallet.id,h.shipment_id,h.order_id,'credit',v_net,'Released Product Sale','hold:'||h.id::text||':sale-release')
     on conflict(reference_key) do nothing;
   end if;
   update public.seller_wallets set balance=balance+v_net,hold_balance=greatest(0,hold_balance-h.gross_sale),updated_at=now() where id=v_wallet.id;
   update public.seller_wallet_holds set status='released',updated_at=now() where id=h.id and status='held';
   update public.shiprocket_shipments set settlement_status='settled',updated_at=now() where id=h.shipment_id;
   v_count:=v_count+1;
 end loop;
 return v_count;
end; $$;
revoke all on function public.release_expired_seller_wallet_holds() from public,anon,authenticated;
grant execute on function public.release_expired_seller_wallet_holds() to service_role;

create or replace function public.request_order_refund(p_order_id uuid,p_reason text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_user uuid:=auth.uid(); v_order public.orders%rowtype; v_delivery timestamptz; v_id uuid;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 select * into v_order from public.orders where id=p_order_id and customer_id=v_user for update;
 if not found then raise exception 'Order not found'; end if;
 if v_order.status<>'delivered' then raise exception 'Refund is available only after delivery'; end if;
 select max(delivered_at) into v_delivery from public.shiprocket_shipments where order_id=p_order_id;
 if v_delivery is null or now()>v_delivery+interval '24 hours' then raise exception 'The 24-hour refund window has expired'; end if;
 if exists(select 1 from public.order_refund_requests where order_id=p_order_id) then raise exception 'A refund request already exists for this order'; end if;
 if length(btrim(coalesce(p_reason,'')))<5 then raise exception 'Please enter a refund reason'; end if;
 insert into public.order_refund_requests(order_id,customer_id,reason,requested_amount)
 values(p_order_id,v_user,btrim(p_reason),coalesce(v_order.total_amount,v_order.subtotal+v_order.delivery_fee))
 returning id into v_id;
 update public.seller_wallet_holds set status='refund_requested',updated_at=now()
 where order_id=p_order_id and status='held';
 return v_id;
end; $$;
revoke all on function public.request_order_refund(uuid,text) from public,anon;
grant execute on function public.request_order_refund(uuid,text) to authenticated;

do $$
begin
 if exists(select 1 from pg_extension where extname='pg_cron') then
   perform cron.unschedule(jobid) from cron.job where jobname='workly-release-seller-wallet-holds';
   perform cron.schedule('workly-release-seller-wallet-holds','*/5 * * * *','select public.release_expired_seller_wallet_holds();');
 end if;
end $$;


create or replace function public.admin_review_order_refund(p_refund_id uuid,p_status text,p_note text default '')
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_admin uuid:=auth.uid(); v_req public.order_refund_requests%rowtype; v_wallet public.customer_wallets%rowtype; h record;
begin
 if v_admin is null or not exists(select 1 from public.profiles where id=v_admin and role='admin') then raise exception 'Admin access required'; end if;
 if p_status not in ('approved','rejected') then raise exception 'Unsupported refund decision'; end if;
 select * into v_req from public.order_refund_requests where id=p_refund_id for update;
 if not found then raise exception 'Refund request not found'; end if;
 if v_req.status<>'pending' then raise exception 'Refund request was already reviewed'; end if;
 if p_status='rejected' then
   update public.order_refund_requests set status='rejected',admin_note=nullif(btrim(p_note),''),reviewed_by=v_admin,reviewed_at=now() where id=p_refund_id;
   update public.seller_wallet_holds set status='held',updated_at=now() where order_id=v_req.order_id and status='refund_requested';
   return jsonb_build_object('status','rejected');
 end if;
 insert into public.customer_wallets(customer_id) values(v_req.customer_id) on conflict(customer_id) do nothing;
 select * into v_wallet from public.customer_wallets where customer_id=v_req.customer_id for update;
 insert into public.customer_wallet_transactions(wallet_id,customer_id,transaction_type,amount,description,reference_key,order_id)
 values(v_wallet.id,v_req.customer_id,'credit',v_req.requested_amount,'Order Refund','order-refund:'||v_req.id::text,v_req.order_id)
 on conflict(reference_key) do nothing;
 if found then update public.customer_wallets set balance=balance+v_req.requested_amount,updated_at=now() where id=v_wallet.id; end if;
 for h in select * from public.seller_wallet_holds where order_id=v_req.order_id and status in ('held','refund_requested') for update
 loop
   update public.seller_wallets set hold_balance=greatest(0,hold_balance-h.gross_sale),updated_at=now() where seller_id=h.seller_id;
   if h.delivery_payer='seller' and coalesce(h.delivery_charge,0)>0 then
     insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
     select h.seller_id,sw.id,h.shipment_id,h.order_id,'debit',h.delivery_charge,'Delivery Charge For Refunded Order','refund:'||h.id::text||':delivery-debit'
     from public.seller_wallets sw where sw.seller_id=h.seller_id on conflict(reference_key) do nothing;
     if found then update public.seller_wallets set balance=balance-h.delivery_charge,updated_at=now() where seller_id=h.seller_id; end if;
   end if;
   update public.seller_wallet_holds set status='refunded',updated_at=now() where id=h.id;
 end loop;
 update public.order_refund_requests set status='paid',admin_note=nullif(btrim(p_note),''),reviewed_by=v_admin,reviewed_at=now() where id=p_refund_id;
 return jsonb_build_object('status','paid','customer_wallet_credit',v_req.requested_amount);
end; $$;
revoke all on function public.admin_review_order_refund(uuid,text,text) from public,anon;
grant execute on function public.admin_review_order_refund(uuid,text,text) to authenticated;


drop policy if exists order_refund_requests_admin_read on public.order_refund_requests;
create policy order_refund_requests_admin_read on public.order_refund_requests for select to authenticated
 using (exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));

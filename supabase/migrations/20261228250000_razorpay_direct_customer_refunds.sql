-- Direct-to-source refunds: customers no longer receive refund credits in an in-app wallet.
alter table public.refund_transactions
  add column if not exists order_id uuid references public.orders(id) on delete restrict,
  add column if not exists order_refund_request_id uuid references public.order_refund_requests(id) on delete restrict,
  add column if not exists cancellation_request_id uuid references public.customer_order_cancellation_requests(id) on delete restrict;

create unique index if not exists refund_transactions_provider_refund_id_unique
  on public.refund_transactions(provider_refund_id)
  where provider_refund_id is not null;

create unique index if not exists refund_transactions_order_request_once
  on public.refund_transactions(order_refund_request_id)
  where order_refund_request_id is not null and status in ('pending','processed');

create unique index if not exists refund_transactions_cancellation_once
  on public.refund_transactions(cancellation_request_id)
  where cancellation_request_id is not null and status in ('pending','processed');

-- Disable new customer wallet withdrawals. Historical ledger rows are retained for audit.
revoke all on function public.request_customer_wallet_withdrawal(uuid,numeric) from public,anon,authenticated;
revoke insert,update,delete on public.customer_wallet_bank_accounts from anon,authenticated;

-- Customer refunds are paid back through Razorpay, never credited to an in-app customer wallet.
create or replace function public.admin_review_order_refund(
 p_refund_id uuid,p_status text,p_note text default ''
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_admin uuid:=auth.uid(); v_req public.order_refund_requests%rowtype;
begin
 if v_admin is null or not exists(select 1 from public.profiles where id=v_admin and role='admin') then
  raise exception 'Admin access required';
 end if;
 if p_status not in ('approved','rejected') then raise exception 'Unsupported refund decision'; end if;
 select * into v_req from public.order_refund_requests where id=p_refund_id for update;
 if not found then raise exception 'Refund request not found'; end if;
 if v_req.status<>'pending' then raise exception 'Refund request was already reviewed'; end if;
 update public.order_refund_requests
 set status=p_status,admin_note=nullif(btrim(p_note),''),reviewed_by=v_admin,reviewed_at=now()
 where id=p_refund_id;
 if p_status='rejected' then
  update public.seller_wallet_holds set status='held',updated_at=now()
  where order_id=v_req.order_id and status='refund_requested';
 end if;
 return jsonb_build_object('status',p_status,'payment_provider','razorpay');
end $$;
revoke all on function public.admin_review_order_refund(uuid,text,text) from public,anon;
grant execute on function public.admin_review_order_refund(uuid,text,text) to authenticated;

create or replace function public.admin_review_order_cancellation(
 p_request_id uuid,p_status text,p_refund_amount numeric default 0,p_admin_note text default null
) returns void
language plpgsql security definer set search_path=''
as $$
declare v_req public.customer_order_cancellation_requests%rowtype;v_order public.orders%rowtype;v_amt numeric(12,2);
begin
 if auth.uid() is null or not exists(select 1 from public.profiles where id=auth.uid() and role='admin') then
  raise exception 'Admin access required';
 end if;
 if p_status not in('approved','rejected') then raise exception 'Invalid cancellation decision'; end if;
 select * into v_req from public.customer_order_cancellation_requests where id=p_request_id for update;
 if not found then raise exception 'Cancellation request not found'; end if;
 if v_req.status<>'pending' then raise exception 'Cancellation request already reviewed'; end if;
 select * into v_order from public.orders where id=v_req.order_id for update;
 if p_status='approved' then
  if v_order.status not in('pending','confirmed') then raise exception 'This order can no longer be cancelled'; end if;
  v_amt:=round(coalesce(p_refund_amount,0),2);
  if v_amt<0 or v_amt>coalesce(v_order.total_amount,v_order.subtotal+coalesce(v_order.delivery_fee,0)) then raise exception 'Refund amount is invalid'; end if;
  if lower(coalesce(v_order.payment_status,'')) in('paid','captured','completed','success') and v_amt<=0 then raise exception 'A paid order requires a positive Razorpay refund amount'; end if;
  update public.orders set status='cancelled' where id=v_order.id;
 end if;
 update public.customer_order_cancellation_requests
 set status=p_status,admin_note=nullif(trim(p_admin_note),''),reviewed_at=now()
 where id=p_request_id;
end $$;
revoke all on function public.admin_review_order_cancellation(uuid,text,numeric,text) from public,anon;
grant execute on function public.admin_review_order_cancellation(uuid,text,numeric,text) to authenticated;

-- Called only after a signed Razorpay refund.processed webhook. Idempotent seller-ledger reversal.
create or replace function public.finalize_razorpay_customer_refund(p_refund_transaction_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_ref public.refund_transactions%rowtype; h record; v_reversal numeric(12,2);
begin
 select * into v_ref from public.refund_transactions where id=p_refund_transaction_id for update;
 if not found or v_ref.status<>'processed' then raise exception 'Only a processed Razorpay refund can be finalized'; end if;
 for h in
  select * from public.seller_wallet_holds
  where order_id=v_ref.order_id and status in ('held','refund_requested','released')
  for update
 loop
  if h.status in ('held','refund_requested') then
   update public.seller_wallets set hold_balance=greatest(0,hold_balance-h.gross_sale),updated_at=now()
   where seller_id=h.seller_id;
   if h.delivery_payer='seller' and coalesce(h.delivery_charge,0)>0 then
    insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
    select h.seller_id,sw.id,h.shipment_id,h.order_id,'debit',h.delivery_charge,'Delivery Charge For Refunded Order','refund:'||h.id::text||':delivery-debit'
    from public.seller_wallets sw where sw.seller_id=h.seller_id on conflict(reference_key) do nothing;
    if found then update public.seller_wallets set balance=balance-h.delivery_charge,updated_at=now() where seller_id=h.seller_id; end if;
   end if;
  elsif h.status='released' then
   v_reversal:=h.gross_sale-case when h.delivery_payer='seller' then coalesce(h.delivery_charge,0) else 0 end;
   if v_reversal>0 then
    insert into public.seller_wallet_transactions(seller_id,wallet_id,shipment_id,order_id,transaction_type,amount,description,reference_key)
    select h.seller_id,sw.id,h.shipment_id,h.order_id,'debit',v_reversal,'Released Sale Reversed For Customer Refund','refund:'||h.id::text||':released-sale-reversal'
    from public.seller_wallets sw where sw.seller_id=h.seller_id on conflict(reference_key) do nothing;
    if found then update public.seller_wallets set balance=balance-v_reversal,updated_at=now() where seller_id=h.seller_id; end if;
   end if;
  end if;
  update public.seller_wallet_holds set status='refunded',updated_at=now() where id=h.id;
 end loop;
 if v_ref.order_refund_request_id then
  update public.order_refund_requests set status='paid',admin_note='Razorpay refund processed',reviewed_at=now() where id=v_ref.order_refund_request_id;
 end if;
 if v_ref.return_request_id then
  update public.return_requests set status='refunded',updated_at=now() where id=v_ref.return_request_id;
 end if;
 if v_ref.cancellation_request_id then
  update public.orders set status='cancelled',payment_status='refunded' where id=v_ref.order_id;
 end if;
 return jsonb_build_object('status','finalized','refund_id',v_ref.id);
end $$;
revoke all on function public.finalize_razorpay_customer_refund(uuid) from public,anon,authenticated;
grant execute on function public.finalize_razorpay_customer_refund(uuid) to service_role;

-- Retire the legacy customer-wallet refund credit entry point.
revoke all on function public.admin_credit_customer_return_refund(uuid,numeric,text) from public,anon,authenticated;
revoke all on function public.request_customer_wallet_withdrawal(uuid,numeric) from public,anon,authenticated;


-- A product refund can be approved only after the Shiprocket reverse shipment is delivered.
create or replace function public.admin_review_order_refund(
 p_refund_id uuid,p_status text,p_note text default ''
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_admin uuid:=auth.uid(); v_req public.order_refund_requests%rowtype;
begin
 if v_admin is null or not exists(select 1 from public.profiles where id=v_admin and role='admin') then raise exception 'Admin access required'; end if;
 if p_status not in ('approved','rejected') then raise exception 'Unsupported refund decision'; end if;
 select * into v_req from public.order_refund_requests where id=p_refund_id for update;
 if not found then raise exception 'Refund request not found'; end if;
 if v_req.status<>'received' then raise exception 'Product must be received through Shiprocket reverse pickup before refund review'; end if;
 update public.order_refund_requests set status=case when p_status='approved' then 'refund_pending' else 'rejected' end,
  admin_note=nullif(btrim(p_note),''),reviewed_by=v_admin,reviewed_at=now() where id=p_refund_id;
 return jsonb_build_object('status',case when p_status='approved' then 'refund_pending' else 'rejected' end,'payment_provider','razorpay');
end $$;
revoke all on function public.admin_review_order_refund(uuid,text,text) from public,anon;
grant execute on function public.admin_review_order_refund(uuid,text,text) to authenticated;

create table public.customer_order_cancellation_requests(
 id uuid primary key default gen_random_uuid(),order_id uuid not null unique references public.orders(id) on delete restrict,customer_id uuid not null references public.profiles(id) on delete restrict,reason text not null,status text not null default 'pending' check(status in('pending','approved','rejected')),admin_note text,created_at timestamptz not null default now(),reviewed_at timestamptz);
alter table public.customer_order_cancellation_requests enable row level security;
create policy "Customers read own cancellation requests" on public.customer_order_cancellation_requests for select to authenticated using(customer_id=(select auth.uid()));
create policy "Customers request own cancellable orders" on public.customer_order_cancellation_requests for insert to authenticated with check(customer_id=(select auth.uid()) and exists(select 1 from public.orders o where o.id=order_id and o.customer_id=(select auth.uid()) and o.status in('pending','confirmed')));
create policy "Admins read cancellation requests" on public.customer_order_cancellation_requests for select to authenticated using(exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));
revoke update,delete on public.customer_order_cancellation_requests from anon,authenticated; grant select,insert on public.customer_order_cancellation_requests to authenticated;
create or replace function public.admin_review_order_cancellation(p_request_id uuid,p_status text,p_refund_amount numeric default 0,p_admin_note text default null) returns void language plpgsql security definer set search_path='' as $$
declare v_req public.customer_order_cancellation_requests%rowtype; v_order public.orders%rowtype; v_wallet public.customer_wallets%rowtype; v_amt numeric(12,2);
begin
 if auth.uid() is null or not exists(select 1 from public.profiles where id=auth.uid() and role='admin') then raise exception 'Admin access required'; end if;
 if p_status not in('approved','rejected') then raise exception 'Invalid cancellation decision'; end if;
 select * into v_req from public.customer_order_cancellation_requests where id=p_request_id for update;
 if not found then raise exception 'Cancellation request not found'; end if;
 if v_req.status<>'pending' then raise exception 'Cancellation request already reviewed'; end if;
 select * into v_order from public.orders where id=v_req.order_id for update;
 if p_status='approved' then
  if v_order.status not in('pending','confirmed') then raise exception 'This order can no longer be cancelled'; end if;
  v_amt:=round(coalesce(p_refund_amount,0),2); if v_amt<0 or v_amt>v_order.subtotal then raise exception 'Refund amount is invalid'; end if;
  update public.orders set status='cancelled' where id=v_order.id;
  if lower(coalesce(v_order.payment_status,'')) in('paid','captured','completed','success') and v_amt>0 then
   insert into public.customer_wallets(customer_id) values(v_req.customer_id) on conflict(customer_id) do nothing;
   select * into v_wallet from public.customer_wallets where customer_id=v_req.customer_id for update;
   insert into public.customer_wallet_transactions(wallet_id,customer_id,transaction_type,amount,description,reference_key,order_id) values(v_wallet.id,v_req.customer_id,'credit',v_amt,'Cancelled Order Refund','order-cancel-refund:'||p_request_id::text,v_order.id);
   update public.customer_wallets set balance=balance+v_amt,updated_at=now() where id=v_wallet.id;
  end if;
 end if;
 update public.customer_order_cancellation_requests set status=p_status,admin_note=nullif(trim(p_admin_note),''),reviewed_at=now() where id=p_request_id;
end $$;
revoke all on function public.admin_review_order_cancellation(uuid,text,numeric,text) from public,anon; grant execute on function public.admin_review_order_cancellation(uuid,text,numeric,text) to authenticated;
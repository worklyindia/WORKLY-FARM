create table if not exists public.cod_refund_payouts (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete restrict,
  customer_id uuid not null references auth.users(id) on delete restrict,
  amount numeric(12,2) not null check (amount > 0),
  account_holder text,
  bank_name text,
  account_number text,
  ifsc_code text,
  upi_id text,
  status text not null default 'pending' check (status in ('pending','paid','rejected')),
  utr_reference text,
  admin_note text,
  reviewed_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  constraint cod_refund_payout_destination check (
    (nullif(btrim(coalesce(upi_id,'')),'') is not null)
    or (nullif(btrim(coalesce(account_holder,'')),'') is not null
      and nullif(btrim(coalesce(bank_name,'')),'') is not null
      and nullif(btrim(coalesce(account_number,'')),'') is not null
      and upper(btrim(coalesce(ifsc_code,''))) ~ '^[A-Z]{4}0[A-Z0-9]{6}$')
  )
);
create index if not exists cod_refund_payouts_customer_idx on public.cod_refund_payouts(customer_id,created_at desc);
alter table public.cod_refund_payouts enable row level security;
revoke all on public.cod_refund_payouts from anon, authenticated;
grant select on public.cod_refund_payouts to authenticated;
create policy cod_refund_payouts_read_own_or_admin on public.cod_refund_payouts
for select to authenticated using (
  customer_id = (select auth.uid())
  or exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin')
);

create or replace function public.submit_cod_refund_payout_details(
 p_order_id uuid,p_account_holder text default null,p_bank_name text default null,
 p_account_number text default null,p_ifsc_code text default null,p_upi_id text default null
) returns uuid language plpgsql security definer set search_path='' as $$
declare v_order public.orders%rowtype; v_amount numeric(12,2); v_returned boolean; v_id uuid;
begin
 if auth.uid() is null then raise exception 'Sign in required'; end if;
 select * into v_order from public.orders where id=p_order_id and customer_id=auth.uid() for update;
 if not found then raise exception 'Order not found'; end if;
 if lower(coalesce(v_order.payment_method,'')) not in ('cod','cash_on_delivery','cash on delivery') then raise exception 'This form is only for COD orders'; end if;
 if lower(coalesce(v_order.status::text,'')) <> 'delivered' then raise exception 'COD order must be delivered first'; end if;
 select exists(select 1 from public.return_requests r where r.order_id=p_order_id and r.customer_id=auth.uid() and lower(r.status)='received') into v_returned;
 if not v_returned then raise exception 'Return must be received and verified before COD refund payout'; end if;
 if nullif(btrim(coalesce(p_upi_id,'')),'') is null then
   if nullif(btrim(coalesce(p_account_holder,'')),'') is null or nullif(btrim(coalesce(p_bank_name,'')),'') is null
      or nullif(btrim(coalesce(p_account_number,'')),'') is null
      or upper(btrim(coalesce(p_ifsc_code,''))) !~ '^[A-Z]{4}0[A-Z0-9]{6}$' then
     raise exception 'Enter valid bank details or a UPI ID';
   end if;
 end if;
 v_amount:=coalesce(v_order.total_amount,v_order.subtotal,0);
 if v_amount<=0 then raise exception 'Refund amount is not valid'; end if;
 insert into public.cod_refund_payouts(order_id,customer_id,amount,account_holder,bank_name,account_number,ifsc_code,upi_id,status)
 values(p_order_id,auth.uid(),v_amount,nullif(btrim(p_account_holder),''),nullif(btrim(p_bank_name),''),nullif(btrim(p_account_number),''),upper(nullif(btrim(p_ifsc_code),'')),nullif(btrim(p_upi_id),''),'pending')
 on conflict(order_id) do update set account_holder=excluded.account_holder,bank_name=excluded.bank_name,
 account_number=excluded.account_number,ifsc_code=excluded.ifsc_code,upi_id=excluded.upi_id
 where cod_refund_payouts.customer_id=auth.uid() and cod_refund_payouts.status='pending'
 returning id into v_id;
 if v_id is null then raise exception 'A refund payout has already been reviewed'; end if;
 return v_id;
end; $$;

create or replace function public.admin_review_cod_refund_payout(
 p_payout_id uuid,p_status text,p_utr_reference text default null,p_admin_note text default null,
 p_cod_remittance_verified boolean default false
) returns void language plpgsql security definer set search_path='' as $$
declare v_req public.cod_refund_payouts%rowtype; v_order public.orders%rowtype;
 v_seller record; v_wallet public.seller_wallets%rowtype; v_seller_total numeric; v_debit numeric;
begin
 if auth.uid() is null or not exists(select 1 from public.profiles where id=auth.uid() and role='admin') then raise exception 'Admin access required'; end if;
 if p_status not in ('paid','rejected') then raise exception 'Invalid payout status'; end if;
 select * into v_req from public.cod_refund_payouts where id=p_payout_id for update;
 if not found then raise exception 'COD refund payout not found'; end if;
 if v_req.status<>'pending' then raise exception 'Payout has already been reviewed'; end if;
 if p_status='paid' then
   if p_cod_remittance_verified is not true then raise exception 'Confirm COD remittance was received before marking paid'; end if;
   if nullif(btrim(coalesce(p_utr_reference,'')),'') is null then raise exception 'UPI transaction reference or bank UTR is required'; end if;
   select * into v_order from public.orders where id=v_req.order_id for update;
   if lower(coalesce(v_order.status::text,''))<>'delivered' or lower(coalesce(v_order.payment_method,'')) not in ('cod','cash_on_delivery','cash on delivery') then raise exception 'Order is not an eligible delivered COD order'; end if;
   if not exists(select 1 from public.return_requests r where r.order_id=v_req.order_id and r.customer_id=v_req.customer_id and lower(r.status)='received') then raise exception 'Return receipt is not verified'; end if;
   select coalesce(sum(quantity*unit_price),0) into v_seller_total from public.order_items where order_id=v_req.order_id;
   if v_seller_total<=0 then raise exception 'Seller order allocation is unavailable'; end if;
   for v_seller in select seller_id,sum(quantity*unit_price) as seller_amount from public.order_items where order_id=v_req.order_id group by seller_id loop
     select * into v_wallet from public.seller_wallets where seller_id=v_seller.seller_id for update;
     if not found then insert into public.seller_wallets(seller_id,balance,currency) values(v_seller.seller_id,0,'INR') returning * into v_wallet; end if;
     v_debit:=round(v_req.amount*(v_seller.seller_amount/v_seller_total),2);
     insert into public.seller_wallet_transactions(seller_id,wallet_id,order_id,transaction_type,amount,description,reference_key)
     values(v_seller.seller_id,v_wallet.id,v_req.order_id,'debit',v_debit,'COD Customer Refund','cod-refund:'||v_req.id::text||':'||v_seller.seller_id::text)
     on conflict(reference_key) do nothing;
     if found then update public.seller_wallets set balance=balance-v_debit,updated_at=now() where id=v_wallet.id; end if;
   end loop;
 end if;
 update public.cod_refund_payouts set status=p_status,
   utr_reference=case when p_status='paid' then btrim(p_utr_reference) else null end,
   admin_note=nullif(btrim(p_admin_note),''),reviewed_by=auth.uid(),reviewed_at=now()
 where id=p_payout_id;
end; $$;

revoke all on function public.submit_cod_refund_payout_details(uuid,text,text,text,text,text) from public,anon;
grant execute on function public.submit_cod_refund_payout_details(uuid,text,text,text,text,text) to authenticated;
revoke all on function public.admin_review_cod_refund_payout(uuid,text,text,text,boolean) from public,anon,authenticated;
grant execute on function public.admin_review_cod_refund_payout(uuid,text,text,text,boolean) to authenticated;

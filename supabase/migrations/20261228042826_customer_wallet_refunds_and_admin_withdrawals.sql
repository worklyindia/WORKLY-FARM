-- Customer Wallet, refund credits and admin-approved bank withdrawals.
create table public.customer_wallets(id uuid primary key default gen_random_uuid(),customer_id uuid not null unique references public.profiles(id) on delete cascade,balance numeric(12,2) not null default 0 check(balance>=0),currency text not null default 'INR' check(currency='INR'),created_at timestamptz not null default now(),updated_at timestamptz not null default now());
create table public.customer_wallet_transactions(id uuid primary key default gen_random_uuid(),wallet_id uuid not null references public.customer_wallets(id) on delete cascade,customer_id uuid not null references public.profiles(id) on delete cascade,transaction_type text not null check(transaction_type in('credit','debit','reversal')),amount numeric(12,2) not null check(amount>0),description text not null,reference_key text not null unique,order_id uuid references public.orders(id) on delete set null,created_at timestamptz not null default now());
create table public.customer_wallet_bank_accounts(id uuid primary key default gen_random_uuid(),customer_id uuid not null references public.profiles(id) on delete cascade,account_holder text not null,bank_name text not null,account_number text not null,ifsc_code text not null,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),constraint customer_wallet_bank_account_number_check check(length(account_number) between 8 and 20),constraint customer_wallet_bank_ifsc_check check(ifsc_code ~* '^[A-Z]{4}0[A-Z0-9]{6}$'));
create table public.customer_wallet_withdrawals(id uuid primary key default gen_random_uuid(),customer_id uuid not null references public.profiles(id) on delete restrict,bank_account_id uuid not null references public.customer_wallet_bank_accounts(id) on delete restrict,amount numeric(12,2) not null check(amount>0),status text not null default 'pending' check(status in('pending','paid','rejected')),utr_reference text,admin_note text,created_at timestamptz not null default now(),reviewed_at timestamptz);
create index customer_wallet_tx_customer_created_idx on public.customer_wallet_transactions(customer_id,created_at desc);
create index customer_wallet_withdrawals_status_created_idx on public.customer_wallet_withdrawals(status,created_at);
alter table public.customer_wallets enable row level security; alter table public.customer_wallet_transactions enable row level security; alter table public.customer_wallet_bank_accounts enable row level security; alter table public.customer_wallet_withdrawals enable row level security;
create policy "Customers read own wallet" on public.customer_wallets for select to authenticated using(customer_id=(select auth.uid()));
create policy "Customers read own wallet transactions" on public.customer_wallet_transactions for select to authenticated using(customer_id=(select auth.uid()));
create policy "Customers read own bank accounts" on public.customer_wallet_bank_accounts for select to authenticated using(customer_id=(select auth.uid()));
create policy "Customers add own bank accounts" on public.customer_wallet_bank_accounts for insert to authenticated with check(customer_id=(select auth.uid()));
create policy "Customers read own withdrawals" on public.customer_wallet_withdrawals for select to authenticated using(customer_id=(select auth.uid()));
create policy "Admins read all customer wallet bank accounts" on public.customer_wallet_bank_accounts for select to authenticated using(exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));
create policy "Admins read all customer wallet withdrawals" on public.customer_wallet_withdrawals for select to authenticated using(exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));
revoke insert,update,delete on public.customer_wallets,public.customer_wallet_transactions,public.customer_wallet_withdrawals from anon,authenticated;
grant select on public.customer_wallets,public.customer_wallet_transactions,public.customer_wallet_bank_accounts,public.customer_wallet_withdrawals to authenticated; grant insert on public.customer_wallet_bank_accounts to authenticated;
create or replace function public.request_customer_wallet_withdrawal(p_bank_account_id uuid,p_amount numeric) returns uuid language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid(); v_wallet public.customer_wallets%rowtype; v_withdrawal uuid; v_amount numeric(12,2);
begin
 if v_uid is null then raise exception 'Authentication required'; end if; v_amount:=round(p_amount,2);
 if v_amount is null or v_amount<=0 then raise exception 'Enter a valid withdrawal amount'; end if;
 if not exists(select 1 from public.customer_wallet_bank_accounts where id=p_bank_account_id and customer_id=v_uid) then raise exception 'Bank account not found'; end if;
 insert into public.customer_wallets(customer_id) values(v_uid) on conflict(customer_id) do nothing;
 select * into v_wallet from public.customer_wallets where customer_id=v_uid for update;
 if v_wallet.balance<v_amount then raise exception 'Insufficient wallet balance'; end if;
 insert into public.customer_wallet_withdrawals(customer_id,bank_account_id,amount) values(v_uid,p_bank_account_id,v_amount) returning id into v_withdrawal;
 update public.customer_wallets set balance=balance-v_amount,updated_at=now() where id=v_wallet.id;
 insert into public.customer_wallet_transactions(wallet_id,customer_id,transaction_type,amount,description,reference_key) values(v_wallet.id,v_uid,'debit',v_amount,'Withdrawal Request','withdrawal:'||v_withdrawal::text);
 return v_withdrawal;
end $$;
revoke all on function public.request_customer_wallet_withdrawal(uuid,numeric) from public,anon; grant execute on function public.request_customer_wallet_withdrawal(uuid,numeric) to authenticated;
create or replace function public.admin_review_customer_wallet_withdrawal(p_withdrawal_id uuid,p_status text,p_utr_reference text default null,p_admin_note text default null) returns void language plpgsql security definer set search_path='' as $$
declare v_req public.customer_wallet_withdrawals%rowtype; v_wallet public.customer_wallets%rowtype;
begin
 if auth.uid() is null or not exists(select 1 from public.profiles where id=auth.uid() and role='admin') then raise exception 'Admin access required'; end if;
 if p_status not in('paid','rejected') then raise exception 'Invalid withdrawal decision'; end if;
 select * into v_req from public.customer_wallet_withdrawals where id=p_withdrawal_id for update;
 if not found then raise exception 'Withdrawal request not found'; end if;
 if v_req.status<>'pending' then raise exception 'Withdrawal has already been reviewed'; end if;
 if p_status='paid' and nullif(trim(coalesce(p_utr_reference,'')),'') is null then raise exception 'UTR reference is required after bank transfer'; end if;
 update public.customer_wallet_withdrawals set status=p_status,utr_reference=nullif(trim(p_utr_reference),''),admin_note=nullif(trim(p_admin_note),''),reviewed_at=now() where id=p_withdrawal_id;
 if p_status='rejected' then
  select * into v_wallet from public.customer_wallets where customer_id=v_req.customer_id for update;
  update public.customer_wallets set balance=balance+v_req.amount,updated_at=now() where id=v_wallet.id;
  insert into public.customer_wallet_transactions(wallet_id,customer_id,transaction_type,amount,description,reference_key) values(v_wallet.id,v_req.customer_id,'reversal',v_req.amount,'Withdrawal Reversed','withdrawal-reversal:'||p_withdrawal_id::text);
 end if;
end $$;
revoke all on function public.admin_review_customer_wallet_withdrawal(uuid,text,text,text) from public,anon; grant execute on function public.admin_review_customer_wallet_withdrawal(uuid,text,text,text) to authenticated;
create or replace function public.admin_credit_customer_return_refund(p_return_request_id uuid,p_amount numeric,p_note text default null) returns uuid language plpgsql security definer set search_path='' as $$
declare v_req public.return_requests%rowtype; v_wallet public.customer_wallets%rowtype; v_tx uuid; v_amount numeric(12,2);
begin
 if auth.uid() is null or not exists(select 1 from public.profiles where id=auth.uid() and role='admin') then raise exception 'Admin access required'; end if;
 v_amount:=round(p_amount,2); if v_amount is null or v_amount<=0 then raise exception 'Refund amount must be positive'; end if;
 select * into v_req from public.return_requests where id=p_return_request_id for update;
 if not found then raise exception 'Return request not found'; end if;
 if v_req.status not in('refund_pending','received') then raise exception 'Return must be received or marked refund pending first'; end if;
 insert into public.customer_wallets(customer_id) values(v_req.customer_id) on conflict(customer_id) do nothing;
 select * into v_wallet from public.customer_wallets where customer_id=v_req.customer_id for update;
 insert into public.customer_wallet_transactions(wallet_id,customer_id,transaction_type,amount,description,reference_key,order_id) values(v_wallet.id,v_req.customer_id,'credit',v_amount,'Order Refund','return-refund:'||p_return_request_id::text,v_req.order_id) on conflict(reference_key) do nothing returning id into v_tx;
 if v_tx is null then raise exception 'Refund has already been credited to the wallet'; end if;
 update public.customer_wallets set balance=balance+v_amount,updated_at=now() where id=v_wallet.id;
 update public.return_requests set status='refunded',admin_note=coalesce(nullif(trim(p_note),''),admin_note),updated_at=now() where id=p_return_request_id;
 insert into public.refund_transactions(return_request_id,provider,amount,status,failure_message) values(p_return_request_id,'manual',v_amount,'processed',nullif(trim(p_note),'')||' Credited to customer wallet.');
 return v_tx;
end $$;
revoke all on function public.admin_credit_customer_return_refund(uuid,numeric,text) from public,anon; grant execute on function public.admin_credit_customer_return_refund(uuid,numeric,text) to authenticated;

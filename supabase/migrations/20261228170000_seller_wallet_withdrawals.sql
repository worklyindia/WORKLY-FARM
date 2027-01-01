-- Seller wallet bank details and withdrawals. Amount is reserved atomically at request time.
create table if not exists public.seller_wallet_bank_accounts (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.seller_profiles(id) on delete restrict,
  account_holder text not null check (length(btrim(account_holder)) between 2 and 120),
  bank_name text not null check (length(btrim(bank_name)) between 2 and 120),
  account_number text not null check (account_number ~ '^[0-9]{6,24}$'),
  ifsc_code text not null check (ifsc_code ~ '^[A-Z]{4}0[A-Z0-9]{6}$'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists seller_wallet_bank_accounts_seller_idx on public.seller_wallet_bank_accounts(seller_id,created_at desc);

create table if not exists public.seller_wallet_withdrawals (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.seller_profiles(id) on delete restrict,
  bank_account_id uuid not null references public.seller_wallet_bank_accounts(id) on delete restrict,
  amount numeric(12,2) not null check (amount > 0),
  status text not null default 'pending' check (status in ('pending','paid','rejected')),
  utr_reference text,
  admin_note text,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  constraint seller_withdrawal_utr_when_paid check (status <> 'paid' or nullif(btrim(utr_reference),'') is not null)
);
create index if not exists seller_wallet_withdrawals_seller_idx on public.seller_wallet_withdrawals(seller_id,created_at desc);
create index if not exists seller_wallet_withdrawals_pending_idx on public.seller_wallet_withdrawals(created_at) where status='pending';
create unique index if not exists seller_wallet_withdrawals_utr_unique on public.seller_wallet_withdrawals(lower(utr_reference)) where status='paid' and utr_reference is not null;

alter table public.seller_wallet_bank_accounts enable row level security;
alter table public.seller_wallet_withdrawals enable row level security;

drop policy if exists seller_reads_own_wallet_bank_accounts on public.seller_wallet_bank_accounts;
create policy seller_reads_own_wallet_bank_accounts on public.seller_wallet_bank_accounts
for select to authenticated using (exists(select 1 from public.seller_profiles sp where sp.id=seller_id and sp.user_id=(select auth.uid())));
drop policy if exists seller_adds_own_wallet_bank_accounts on public.seller_wallet_bank_accounts;
create policy seller_adds_own_wallet_bank_accounts on public.seller_wallet_bank_accounts
for insert to authenticated with check (exists(select 1 from public.seller_profiles sp where sp.id=seller_id and sp.user_id=(select auth.uid()) and sp.verification_status='approved' and sp.is_suspended=false));
drop policy if exists admin_reads_seller_wallet_bank_accounts on public.seller_wallet_bank_accounts;
create policy admin_reads_seller_wallet_bank_accounts on public.seller_wallet_bank_accounts
for select to authenticated using (exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));

drop policy if exists seller_reads_own_wallet_withdrawals on public.seller_wallet_withdrawals;
create policy seller_reads_own_wallet_withdrawals on public.seller_wallet_withdrawals
for select to authenticated using (exists(select 1 from public.seller_profiles sp where sp.id=seller_id and sp.user_id=(select auth.uid())));
drop policy if exists admin_reads_seller_wallet_withdrawals on public.seller_wallet_withdrawals;
create policy admin_reads_seller_wallet_withdrawals on public.seller_wallet_withdrawals
for select to authenticated using (exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));

revoke all on public.seller_wallet_bank_accounts from anon, authenticated;
revoke all on public.seller_wallet_withdrawals from anon, authenticated;
grant select,insert on public.seller_wallet_bank_accounts to authenticated;
grant select on public.seller_wallet_withdrawals to authenticated;

create or replace function public.request_seller_wallet_withdrawal(p_bank_account_id uuid,p_amount numeric)
returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_uid uuid:=auth.uid(); v_seller public.seller_profiles%rowtype; v_wallet public.seller_wallets%rowtype; v_amount numeric(12,2); v_id uuid;
begin
 if v_uid is null then raise exception 'Authentication required'; end if;
 v_amount:=round(p_amount,2);
 if v_amount is null or v_amount<=0 then raise exception 'Enter a valid withdrawal amount'; end if;
 select * into v_seller from public.seller_profiles where user_id=v_uid and verification_status='approved' and is_suspended=false for update;
 if not found then raise exception 'Approved active seller account required'; end if;
 if not exists(select 1 from public.seller_wallet_bank_accounts where id=p_bank_account_id and seller_id=v_seller.id) then raise exception 'Bank account does not belong to this seller'; end if;
 select * into v_wallet from public.seller_wallets where seller_id=v_seller.id for update;
 if not found then raise exception 'Seller wallet not found'; end if;
 if v_wallet.balance<v_amount then raise exception 'Insufficient available wallet balance'; end if;
 insert into public.seller_wallet_withdrawals(seller_id,bank_account_id,amount) values(v_seller.id,p_bank_account_id,v_amount) returning id into v_id;
 update public.seller_wallets set balance=balance-v_amount,updated_at=now() where id=v_wallet.id;
 insert into public.seller_wallet_transactions(seller_id,wallet_id,transaction_type,amount,description,reference_key)
 values(v_seller.id,v_wallet.id,'debit',v_amount,'Seller Wallet Withdrawal','seller-withdrawal:'||v_id::text);
 return v_id;
end;
$function$;

create or replace function public.admin_review_seller_wallet_withdrawal(p_withdrawal_id uuid,p_status text,p_utr_reference text default null,p_admin_note text default null)
returns void language plpgsql security definer set search_path=''
as $function$
declare v_req public.seller_wallet_withdrawals%rowtype; v_wallet public.seller_wallets%rowtype; v_admin uuid:=auth.uid();
begin
 if v_admin is null or not exists(select 1 from public.profiles where id=v_admin and role='admin') then raise exception 'Admin access required'; end if;
 if p_status not in ('paid','rejected') then raise exception 'Invalid withdrawal decision'; end if;
 if p_status='paid' and nullif(btrim(coalesce(p_utr_reference,'')),'') is null then raise exception 'UTR reference is required after bank transfer'; end if;
 select * into v_req from public.seller_wallet_withdrawals where id=p_withdrawal_id for update;
 if not found then raise exception 'Withdrawal request not found'; end if;
 if v_req.status<>'pending' then raise exception 'Withdrawal has already been reviewed'; end if;
 select * into v_wallet from public.seller_wallets where seller_id=v_req.seller_id for update;
 if not found then raise exception 'Seller wallet not found'; end if;
 if p_status='rejected' then
   insert into public.seller_wallet_transactions(seller_id,wallet_id,transaction_type,amount,description,reference_key)
   values(v_req.seller_id,v_wallet.id,'credit',v_req.amount,'Rejected Withdrawal Reversal','seller-withdrawal-reversal:'||v_req.id::text)
   on conflict(reference_key) do nothing;
   if found then
     update public.seller_wallets set balance=balance+v_req.amount,updated_at=now() where id=v_wallet.id;
   end if;
 end if;
 update public.seller_wallet_withdrawals set status=p_status,utr_reference=case when p_status='paid' then btrim(p_utr_reference) else null end,admin_note=nullif(btrim(p_admin_note),''),reviewed_at=now() where id=p_withdrawal_id;
end;
$function$;

revoke all on function public.request_seller_wallet_withdrawal(uuid,numeric) from public,anon;
grant execute on function public.request_seller_wallet_withdrawal(uuid,numeric) to authenticated;
revoke all on function public.admin_review_seller_wallet_withdrawal(uuid,text,text,text) from public,anon;
grant execute on function public.admin_review_seller_wallet_withdrawal(uuid,text,text,text) to authenticated;

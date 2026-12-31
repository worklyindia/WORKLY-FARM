create or replace function public.request_seller_wallet_withdrawal(p_bank_account_id uuid, p_amount numeric)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
 v_uid uuid:=auth.uid();
 v_seller public.seller_profiles%rowtype;
 v_wallet public.seller_wallets%rowtype;
 v_amount numeric(12,2);
 v_id uuid;
begin
 if v_uid is null then raise exception 'Authentication required'; end if;
 v_amount:=round(p_amount,2);
 if v_amount is null or v_amount<=0 then raise exception 'Enter a valid withdrawal amount'; end if;
 select * into v_seller from public.seller_profiles where user_id=v_uid and verification_status='approved' and is_suspended=false for update;
 if not found then raise exception 'Approved active seller account required'; end if;
 if not exists(select 1 from public.seller_wallet_bank_accounts where id=p_bank_account_id and seller_id=v_seller.id) then raise exception 'Bank account does not belong to this seller'; end if;
 select * into v_wallet from public.seller_wallets where seller_id=v_seller.id for update;
 if not found then raise exception 'Seller wallet not found'; end if;
 if coalesce(v_wallet.hold_balance,0)<0 then raise exception 'Withdrawal unavailable while Hold Balance recovery is due'; end if;
 if v_wallet.balance<v_amount then raise exception 'Insufficient available wallet balance'; end if;
 insert into public.seller_wallet_withdrawals(seller_id,bank_account_id,amount) values(v_seller.id,p_bank_account_id,v_amount) returning id into v_id;
 update public.seller_wallets set balance=balance-v_amount,updated_at=now() where id=v_wallet.id;
 insert into public.seller_wallet_transactions(seller_id,wallet_id,transaction_type,amount,description,reference_key)
 values(v_seller.id,v_wallet.id,'debit',v_amount,'Seller Wallet Withdrawal','seller-withdrawal:'||v_id::text);
 return v_id;
end;
$function$;

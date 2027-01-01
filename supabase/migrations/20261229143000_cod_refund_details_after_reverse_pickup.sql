create or replace function public.submit_cod_refund_payout_details(
 p_order_id uuid,p_account_holder text default null,p_bank_name text default null,
 p_account_number text default null,p_ifsc_code text default null,p_upi_id text default null
) returns uuid language plpgsql security definer set search_path='' as $$
declare v_order public.orders%rowtype; v_amount numeric(12,2); v_picked_up boolean; v_id uuid;
begin
 if auth.uid() is null then raise exception 'Sign in required'; end if;
 select * into v_order from public.orders where id=p_order_id and customer_id=auth.uid() for update;
 if not found then raise exception 'Order not found'; end if;
 if lower(coalesce(v_order.payment_method,'')) not in ('cod','cash_on_delivery','cash on delivery') then raise exception 'This form is only for COD orders'; end if;
 if lower(coalesce(v_order.status::text,'')) <> 'delivered' then raise exception 'Order must have been delivered before return pickup'; end if;
 select exists(
   select 1 from public.shiprocket_return_shipments s
   where s.order_id=p_order_id
   and (
    lower(coalesce(s.current_status,'')) like '%picked up%'
    or lower(coalesce(s.current_status,'')) like '%picked-up%'
    or lower(coalesce(s.current_status,'')) like '%pickup completed%'
    or lower(coalesce(s.current_status,'')) like '%in transit%'
    or lower(coalesce(s.current_status,'')) like '%shipped%'
    or lower(coalesce(s.current_status,'')) like '%delivered%'
   )
 ) into v_picked_up;
 if not v_picked_up then raise exception 'Bank details become available after Shiprocket confirms the return pickup'; end if;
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

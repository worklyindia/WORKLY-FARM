create or replace function public.request_customer_order_cancellation(p_order_id uuid,p_reason text)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_order public.orders%rowtype; v_request_id uuid;
begin
 if v_user is null then raise exception 'Sign in required'; end if;
 if nullif(trim(p_reason),'') is null then raise exception 'Cancellation reason is required'; end if;
 select * into v_order from public.orders where id=p_order_id and customer_id=v_user for update;
 if not found then raise exception 'Order not found'; end if;
 if v_order.status::text not in ('pending','confirmed') then raise exception 'This order can no longer be cancelled'; end if;
 if public.order_has_courier_handover(p_order_id) then raise exception 'Cancellation is unavailable after courier handover'; end if;
 insert into public.customer_order_cancellation_requests(order_id,customer_id,reason,status,admin_note,reviewed_at)
 values(p_order_id,v_user,trim(p_reason),'approved','Customer cancellation accepted automatically',now()) returning id into v_request_id;
 update public.orders set status='cancelled' where id=p_order_id;
 return v_request_id;
exception when unique_violation then raise exception 'A cancellation request already exists for this order';
end; $$;
revoke all on function public.request_customer_order_cancellation(uuid,text) from public,anon;
grant execute on function public.request_customer_order_cancellation(uuid,text) to authenticated;

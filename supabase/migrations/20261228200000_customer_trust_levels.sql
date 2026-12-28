create or replace function public.get_customer_trust_stats(p_customer_id uuid default auth.uid())
returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare
  v_uid uuid := auth.uid();
  v_total integer := 0; v_delivered integer := 0; v_cancelled integer := 0;
  v_cancel_requests integer := 0; v_refund_requests integer := 0;
  v_shipments integer := 0; v_ontime integer := 0; v_ontime_rate numeric := 0;
  v_completion numeric := 0; v_level text := 'New Customer'; v_next text := 'Silver Customer';
  v_target integer := 5; v_progress numeric := 0; v_required_rate numeric := 80;
begin
  if v_uid is null or p_customer_id is null or v_uid <> p_customer_id then
    raise exception 'You can view only your own customer performance.';
  end if;

  select count(*)::int,
    count(*) filter(where status='delivered')::int,
    count(*) filter(where status='cancelled')::int
  into v_total,v_delivered,v_cancelled
  from public.orders where customer_id=v_uid;

  select count(*)::int into v_cancel_requests
  from public.customer_order_cancellation_requests
  where customer_id=v_uid and status not in ('rejected','cancelled');

  select count(distinct order_id)::int into v_refund_requests
  from (
    select order_id from public.order_refund_requests
      where customer_id=v_uid and status not in ('rejected','cancelled')
    union
    select order_id from public.return_requests
      where customer_id=v_uid and status not in ('rejected','cancelled')
  ) q;

  select count(*)::int,
    count(*) filter(where delivered_at is not null and delivered_at<=etd)::int
  into v_shipments,v_ontime
  from public.shiprocket_shipments s
  join public.orders o on o.id=s.order_id
  where o.customer_id=v_uid and s.delivered_at is not null and s.etd is not null;

  v_ontime_rate := case when v_shipments=0 then 0 else round(100.0*v_ontime/v_shipments,1) end;
  v_completion := case when v_total=0 then 0 else round(100.0*v_delivered/v_total,1) end;

  -- Missing carrier ETA data is neutral, never a reason to deny a customer level.
  if v_delivered>=100 and (v_shipments=0 or v_ontime_rate>=95) then
    v_level:='Diamond Customer'; v_next:='Diamond Customer'; v_target:=100; v_required_rate:=95;
  elsif v_delivered>=50 and (v_shipments=0 or v_ontime_rate>=90) then
    v_level:='Platinum Customer'; v_next:='Diamond Customer'; v_target:=100; v_required_rate:=95;
  elsif v_delivered>=20 and (v_shipments=0 or v_ontime_rate>=85) then
    v_level:='Gold Customer'; v_next:='Platinum Customer'; v_target:=50; v_required_rate:=90;
  elsif v_delivered>=5 and (v_shipments=0 or v_ontime_rate>=80) then
    v_level:='Silver Customer'; v_next:='Gold Customer'; v_target:=20; v_required_rate:=85;
  else
    if v_delivered<5 then v_target:=5; v_required_rate:=80;
    elsif v_delivered<20 then v_target:=20; v_required_rate:=85;
    elsif v_delivered<50 then v_target:=50; v_required_rate:=90;
    else v_target:=100; v_required_rate:=95;
    end if;
  end if;

  v_progress := case
    when v_level='Diamond Customer' then 100
    when v_shipments=0 then least(100,round(100.0*v_delivered/greatest(v_target,1),1))
    else least(100,
      round(least(100.0*v_delivered/greatest(v_target,1),
        case when v_ontime_rate>=v_required_rate then 100.0
             else 100.0*v_ontime_rate/greatest(v_required_rate,1) end),1))
  end;

  return jsonb_build_object(
    'customer_id',v_uid,'total_orders',v_total,'delivered_orders',v_delivered,
    'cancelled_orders',v_cancelled,'cancellation_requests',v_cancel_requests,
    'refund_return_requests',v_refund_requests,'tracked_deliveries',v_shipments,
    'on_time_deliveries',v_ontime,'on_time_delivery_rate',v_ontime_rate,
    'tracking_data_available',v_shipments>0,
    'order_completion_rate',v_completion,'current_level',v_level,'next_level',v_next,
    'next_level_orders',v_target,'required_on_time_rate',v_required_rate,
    'level_progress',v_progress
  );
end;
$$;
revoke all on function public.get_customer_trust_stats(uuid) from public;
grant execute on function public.get_customer_trust_stats(uuid) to authenticated;

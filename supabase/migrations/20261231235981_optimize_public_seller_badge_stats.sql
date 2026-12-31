create or replace function public.get_seller_level_stats(p_seller_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  v_total integer := 0;
  v_delivered integer := 0;
  v_cancelled integer := 0;
  v_refunds integer := 0;
  v_faults integer := 0;
  v_products integer := 0;
  v_rating numeric := 0;
  v_reviews integer := 0;
  v_ontime numeric := 0;
  v_completion numeric := 0;
  v_refund_rate numeric := 0;
  v_fault_rate numeric := 0;
  v_level text := 'New Seller';
  v_next text := 'Bronze Seller';
  v_target integer := 10;
  v_progress numeric := 0;
  v_since timestamptz;
begin
  if p_seller_id is null or not exists (
    select 1 from public.seller_profiles sp
    where sp.id=p_seller_id
      and sp.verification_status='approved'
      and coalesce(sp.is_suspended,false)=false
  ) then
    return null;
  end if;

  select created_at into v_since
  from public.seller_profiles where id=p_seller_id;

  -- Common badge inputs only. Public product-card requests return before
  -- running refund, return and carrier-performance aggregates.
  select count(distinct oi.order_id)::int,
         count(distinct oi.order_id) filter(where o.status='delivered')::int,
         count(distinct oi.order_id) filter(where o.status='cancelled')::int
    into v_total,v_delivered,v_cancelled
  from public.order_items oi
  join public.orders o on o.id=oi.order_id
  where oi.seller_id=p_seller_id;

  select count(*)::int into v_products
  from public.products where seller_id=p_seller_id;

  select coalesce(round(avg(pr.rating)::numeric,2),0),count(*)::int
    into v_rating,v_reviews
  from public.product_reviews pr
  join public.products p on p.id=pr.product_id
  where p.seller_id=p_seller_id;

  select count(distinct order_id)::int into v_faults
  from public.marketplace_trust_events
  where subject_type='seller'
    and subject_id=p_seller_id
    and event_code in ('seller_wrong_item','seller_quality_failure','seller_no_dispatch');

  v_fault_rate := case when v_total=0 then 0
    else round(100.0*v_faults/v_total,1) end;

  if v_delivered>=750 and v_fault_rate<=2 and v_rating>=4.6 then
    v_level:='Diamond Seller'; v_next:='Diamond Seller'; v_target:=750;
  elsif v_delivered>=300 and v_fault_rate<=4 and v_rating>=4.3 then
    v_level:='Platinum Seller'; v_next:='Diamond Seller'; v_target:=750;
  elsif v_delivered>=100 and v_fault_rate<=6 and v_rating>=4.0 then
    v_level:='Gold Seller'; v_next:='Platinum Seller'; v_target:=300;
  elsif v_delivered>=30 and v_fault_rate<=8 and v_rating>=3.8 then
    v_level:='Silver Seller'; v_next:='Gold Seller'; v_target:=100;
  elsif v_delivered>=10 and v_fault_rate<=10 and v_rating>=3.5 then
    v_level:='Bronze Seller'; v_next:='Silver Seller'; v_target:=30;
  end if;

  v_progress := case when v_level='Diamond Seller' then 100
    else least(100,round(100.0*v_delivered/greatest(v_target,1),1)) end;

  if auth.uid() is null or (
    not exists(select 1 from public.seller_profiles sp
      where sp.id=p_seller_id and sp.user_id=auth.uid())
    and not exists(select 1 from public.profiles p
      where p.id=auth.uid() and p.role='admin')
  ) then
    return jsonb_build_object(
      'seller_id',p_seller_id,'seller_since',v_since,
      'product_count',v_products,'current_level',v_level,
      'next_level',v_next,'next_level_orders',v_target,
      'level_progress',v_progress
    );
  end if;

  -- Private seller/admin dashboard aggregates are calculated only after
  -- the caller has passed the ownership/admin check above.
  select count(distinct r.order_id)::int into v_refunds
  from (
    select order_id from public.order_refund_requests
      where status not in ('rejected','cancelled')
    union
    select order_id from public.return_requests
      where status not in ('rejected','cancelled')
  ) r
  where exists(
    select 1 from public.order_items oi
    where oi.order_id=r.order_id and oi.seller_id=p_seller_id
  );

  select coalesce(round(
    100.0*count(*) filter(where delivered_at is not null and etd is not null and delivered_at<=etd)
    / nullif(count(*) filter(where delivered_at is not null and etd is not null),0),1
  ),0)
  into v_ontime
  from public.shiprocket_shipments where seller_id=p_seller_id;

  v_completion := case when v_delivered+v_cancelled=0 then 0
    else round(100.0*v_delivered/(v_delivered+v_cancelled),1) end;
  v_refund_rate := case when v_total=0 then 0
    else round(100.0*v_refunds/v_total,1) end;

  return jsonb_build_object(
    'seller_id',p_seller_id,'seller_since',v_since,
    'total_orders',v_total,'delivered_orders',v_delivered,
    'cancelled_orders',v_cancelled,'refund_requests',v_refunds,
    'refund_rate',v_refund_rate,'verified_seller_faults',v_faults,
    'verified_seller_fault_rate',v_fault_rate,
    'completion_rate',v_completion,'on_time_delivery_rate',v_ontime,
    'average_rating',v_rating,'review_count',v_reviews,
    'product_count',v_products,'current_level',v_level,
    'next_level',v_next,'next_level_orders',v_target,
    'level_progress',v_progress,
    'quality_requirements',jsonb_build_object(
      'max_verified_seller_fault_rate',
      case v_next when 'Bronze Seller' then 10 when 'Silver Seller' then 8
        when 'Gold Seller' then 6 when 'Platinum Seller' then 4 else 2 end,
      'min_rating',
      case v_next when 'Bronze Seller' then 3.5 when 'Silver Seller' then 3.8
        when 'Gold Seller' then 4.0 when 'Platinum Seller' then 4.3 else 4.6 end
    )
  );
end;
$function$;

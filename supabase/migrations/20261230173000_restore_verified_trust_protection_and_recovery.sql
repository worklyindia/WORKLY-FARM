-- Verified marketplace trust events. Only an administrator can add an event;
-- checkout enforcement and recovery are evaluated automatically from this ledger.
create table if not exists public.marketplace_trust_events (
  id uuid primary key default gen_random_uuid(),
  subject_type text not null check (subject_type in ('customer','seller')),
  subject_id uuid not null,
  order_id uuid not null references public.orders(id) on delete restrict,
  event_code text not null check (event_code in (
    'customer_cod_refusal','customer_unavailable',
    'seller_wrong_item','seller_quality_failure','seller_no_dispatch'
  )),
  reason text not null check (length(trim(reason)) between 8 and 1000),
  evidence_ref text not null check (length(trim(evidence_ref)) between 3 and 500),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  unique(subject_type, order_id, event_code),
  check (
    (subject_type='customer' and event_code in ('customer_cod_refusal','customer_unavailable'))
    or
    (subject_type='seller' and event_code in ('seller_wrong_item','seller_quality_failure','seller_no_dispatch'))
  )
);

create index if not exists marketplace_trust_events_subject_recent_idx
  on public.marketplace_trust_events(subject_type,subject_id,created_at desc);

alter table public.marketplace_trust_events enable row level security;
revoke all on public.marketplace_trust_events from anon, authenticated;

create or replace function public.admin_record_marketplace_trust_event(
  p_subject_type text,
  p_subject_id uuid,
  p_order_id uuid,
  p_event_code text,
  p_reason text,
  p_evidence_ref text
) returns uuid
language plpgsql security definer set search_path=''
as $$
declare v_id uuid;
begin
  if auth.uid() is null or not exists (
    select 1 from public.profiles where id=auth.uid() and role='admin'
  ) then raise exception 'Admin access required'; end if;

  if p_subject_type not in ('customer','seller') or p_subject_id is null or p_order_id is null
    or p_event_code is null or p_reason is null or length(trim(p_reason))<8
    or p_evidence_ref is null or length(trim(p_evidence_ref))<3 then
    raise exception 'Complete verified event details and evidence reference are required';
  end if;

  if p_subject_type='customer' then
    if p_event_code not in ('customer_cod_refusal','customer_unavailable') then
      raise exception 'Invalid customer event code';
    end if;
    if not exists(select 1 from public.orders where id=p_order_id
      and customer_id=p_subject_id and payment_method='cod') then
      raise exception 'Customer event must reference their COD order';
    end if;
  else
    if p_event_code not in ('seller_wrong_item','seller_quality_failure','seller_no_dispatch') then
      raise exception 'Invalid seller event code';
    end if;
    if not exists(select 1 from public.order_items where order_id=p_order_id and seller_id=p_subject_id) then
      raise exception 'Seller event must reference an order containing that seller';
    end if;
  end if;

  insert into public.marketplace_trust_events(subject_type,subject_id,order_id,event_code,reason,evidence_ref,created_by)
  values(p_subject_type,p_subject_id,p_order_id,p_event_code,trim(p_reason),trim(p_evidence_ref),auth.uid())
  on conflict(subject_type,order_id,event_code) do nothing
  returning id into v_id;

  if v_id is null then
    select id into v_id from public.marketplace_trust_events
    where subject_type=p_subject_type and order_id=p_order_id and event_code=p_event_code;
  end if;
  return v_id;
end;
$$;
revoke all on function public.admin_record_marketplace_trust_event(text,uuid,uuid,text,text,text) from public, anon;
grant execute on function public.admin_record_marketplace_trust_event(text,uuid,uuid,text,text,text) to authenticated;

create or replace function public.customer_cod_restricted(p_customer_id uuid)
returns boolean
language plpgsql stable security definer set search_path=''
as $$
declare v_last_failure timestamptz; v_failures integer; v_recovered integer;
begin
  select max(created_at),count(distinct order_id)::int into v_last_failure,v_failures
  from public.marketplace_trust_events
  where subject_type='customer' and subject_id=p_customer_id
    and event_code in ('customer_cod_refusal','customer_unavailable')
    and created_at>=now()-interval '90 days';
  if v_failures<3 or v_last_failure is null then return false; end if;
  select count(distinct o.id)::int into v_recovered
  from public.orders o
  where o.customer_id=p_customer_id and o.payment_method='cod'
    and o.status='delivered' and o.created_at>v_last_failure;
  return v_recovered<3;
end;
$$;
revoke all on function public.customer_cod_restricted(uuid) from public, anon, authenticated;

create or replace function public.seller_order_intake_restricted(p_seller_id uuid)
returns boolean
language plpgsql stable security definer set search_path=''
as $$
declare v_last_event timestamptz; v_events integer; v_recovered integer;
begin
  select max(created_at),count(*)::int into v_last_event,v_events
  from public.marketplace_trust_events
  where subject_type='seller' and subject_id=p_seller_id
    and event_code in ('seller_wrong_item','seller_quality_failure','seller_no_dispatch')
    and created_at>=now()-interval '90 days';
  if v_events<3 or v_last_event is null then return false; end if;
  select count(distinct o.id)::int into v_recovered
  from public.orders o join public.order_items oi on oi.order_id=o.id
  where oi.seller_id=p_seller_id and o.status='delivered' and o.created_at>v_last_event;
  return v_recovered<5;
end;
$$;
revoke all on function public.seller_order_intake_restricted(uuid) from public, anon, authenticated;

create or replace function public.get_customer_protection_status(p_customer_id uuid default auth.uid())
returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid(); v_last timestamptz; v_failures integer:=0; v_recovered integer:=0; v_restricted boolean:=false;
begin
  if v_uid is null or p_customer_id is distinct from v_uid then raise exception 'You can view only your own protection status'; end if;
  select max(created_at),count(*)::int into v_last,v_failures
  from public.marketplace_trust_events
  where subject_type='customer' and subject_id=v_uid
    and event_code in ('customer_cod_refusal','customer_unavailable')
    and created_at>=now()-interval '90 days';
  if v_last is not null then
    select count(distinct id)::int into v_recovered from public.orders
    where customer_id=v_uid and payment_method='cod' and status='delivered' and created_at>v_last;
  end if;
  v_restricted:=v_failures>=3 and v_recovered<3;
  return jsonb_build_object('cod_restricted',v_restricted,'verified_failures_90d',v_failures,
    'successful_deliveries_after_last_event',v_recovered,'recovery_deliveries_required',3,
    'review_window_days',90,'last_verified_event_at',v_last);
end;
$$;
revoke all on function public.get_customer_protection_status(uuid) from public;
grant execute on function public.get_customer_protection_status(uuid) to authenticated;

create or replace function public.get_seller_protection_status(p_seller_id uuid)
returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid(); v_seller uuid; v_last timestamptz; v_events integer:=0; v_recovered integer:=0; v_restricted boolean:=false;
begin
  select id into v_seller from public.seller_profiles where id=p_seller_id and user_id=v_uid;
  if v_uid is null or v_seller is null then raise exception 'You can view only your own seller protection status'; end if;
  select max(created_at),count(distinct order_id)::int into v_last,v_events
  from public.marketplace_trust_events
  where subject_type='seller' and subject_id=p_seller_id
    and event_code in ('seller_wrong_item','seller_quality_failure','seller_no_dispatch')
    and created_at>=now()-interval '90 days';
  if v_last is not null then
    select count(distinct o.id)::int into v_recovered
    from public.orders o join public.order_items oi on oi.order_id=o.id
    where oi.seller_id=p_seller_id and o.status='delivered' and o.created_at>v_last;
  end if;
  v_restricted:=v_events>=3 and v_recovered<5;
  return jsonb_build_object('new_order_intake_restricted',v_restricted,'verified_events_90d',v_events,
    'successful_deliveries_after_last_event',v_recovered,'recovery_deliveries_required',5,
    'review_window_days',90,'last_verified_event_at',v_last);
end;
$$;
revoke all on function public.get_seller_protection_status(uuid) from public;
grant execute on function public.get_seller_protection_status(uuid) to authenticated;


-- Recalculate seller reputation from verified seller-fault events, not all customer refund requests
-- or customer-initiated cancellations. Those remain visible metrics but are not automatic penalties.
create or replace function public.get_seller_level_stats(p_seller_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_total integer := 0; v_delivered integer := 0; v_cancelled integer := 0;
  v_refunds integer := 0; v_faults integer := 0; v_products integer := 0;
  v_rating numeric := 0; v_reviews integer := 0; v_ontime numeric := 0;
  v_completion numeric := 0; v_refund_rate numeric := 0; v_fault_rate numeric := 0;
  v_level text := 'New Seller'; v_next text := 'Bronze Seller'; v_target integer := 10;
  v_progress numeric := 0; v_since timestamptz;
begin
  if p_seller_id is null or not exists (
    select 1 from public.seller_profiles sp where sp.id=p_seller_id
      and sp.verification_status='approved' and coalesce(sp.is_suspended,false)=false
  ) then return null; end if;

  select created_at into v_since from public.seller_profiles where id=p_seller_id;
  select count(distinct oi.order_id)::int,
    count(distinct oi.order_id) filter(where o.status='delivered')::int,
    count(distinct oi.order_id) filter(where o.status='cancelled')::int
  into v_total,v_delivered,v_cancelled
  from public.order_items oi join public.orders o on o.id=oi.order_id
  where oi.seller_id=p_seller_id;

  select count(*)::int into v_products from public.products where seller_id=p_seller_id;
  select coalesce(round(avg(pr.rating)::numeric,2),0),count(*)::int
  into v_rating,v_reviews
  from public.product_reviews pr join public.products p on p.id=pr.product_id
  where p.seller_id=p_seller_id;

  select count(distinct r.order_id)::int into v_refunds from (
    select order_id from public.order_refund_requests where status not in ('rejected','cancelled')
    union
    select order_id from public.return_requests where status not in ('rejected','cancelled')
  ) r where exists(select 1 from public.order_items oi where oi.order_id=r.order_id and oi.seller_id=p_seller_id);

  select count(distinct order_id)::int into v_faults
  from public.marketplace_trust_events
  where subject_type='seller' and subject_id=p_seller_id
    and event_code in ('seller_wrong_item','seller_quality_failure','seller_no_dispatch');

  select coalesce(round(100.0*count(*) filter(where delivered_at is not null and etd is not null and delivered_at<=etd)
    / nullif(count(*) filter(where delivered_at is not null and etd is not null),0),1),0)
  into v_ontime from public.shiprocket_shipments where seller_id=p_seller_id;

  v_completion := case when v_delivered+v_cancelled=0 then 0 else round(100.0*v_delivered/(v_delivered+v_cancelled),1) end;
  v_refund_rate := case when v_total=0 then 0 else round(100.0*v_refunds/v_total,1) end;
  v_fault_rate := case when v_total=0 then 0 else round(100.0*v_faults/v_total,1) end;

  if v_delivered>=750 and v_fault_rate<=2 and v_rating>=4.6 then v_level:='Diamond Seller'; v_next:='Diamond Seller'; v_target:=750;
  elsif v_delivered>=300 and v_fault_rate<=4 and v_rating>=4.3 then v_level:='Platinum Seller'; v_next:='Diamond Seller'; v_target:=750;
  elsif v_delivered>=100 and v_fault_rate<=6 and v_rating>=4.0 then v_level:='Gold Seller'; v_next:='Platinum Seller'; v_target:=300;
  elsif v_delivered>=30 and v_fault_rate<=8 and v_rating>=3.8 then v_level:='Silver Seller'; v_next:='Gold Seller'; v_target:=100;
  elsif v_delivered>=10 and v_fault_rate<=10 and v_rating>=3.5 then v_level:='Bronze Seller'; v_next:='Silver Seller'; v_target:=30;
  end if;
  v_progress := case when v_level='Diamond Seller' then 100 else least(100,round(100.0*v_delivered/greatest(v_target,1),1)) end;

  return jsonb_build_object(
    'seller_id',p_seller_id,'seller_since',v_since,'total_orders',v_total,
    'delivered_orders',v_delivered,'cancelled_orders',v_cancelled,'refund_requests',v_refunds,
    'refund_rate',v_refund_rate,'verified_seller_faults',v_faults,'verified_seller_fault_rate',v_fault_rate,
    'completion_rate',v_completion,'on_time_delivery_rate',v_ontime,
    'average_rating',v_rating,'review_count',v_reviews,'product_count',v_products,
    'current_level',v_level,'next_level',v_next,'next_level_orders',v_target,'level_progress',v_progress,
    'quality_requirements',jsonb_build_object(
      'max_verified_seller_fault_rate',case v_next when 'Bronze Seller' then 10 when 'Silver Seller' then 8 when 'Gold Seller' then 6 when 'Platinum Seller' then 4 else 2 end,
      'min_rating',case v_next when 'Bronze Seller' then 3.5 when 'Silver Seller' then 3.8 when 'Gold Seller' then 4.0 when 'Platinum Seller' then 4.3 else 4.6 end
    )
  );
end;
$$;
revoke all on function public.get_seller_level_stats(uuid) from public;
grant execute on function public.get_seller_level_stats(uuid) to anon, authenticated;


-- Enforce trust restrictions at the database boundary without replacing current checkout RPCs.
create or replace function public.enforce_customer_cod_trust_guard()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
  if new.payment_method='cod' and public.customer_cod_restricted(new.customer_id) then
    raise exception 'Cash On Delivery Is Temporarily Unavailable After Repeated Verified Delivery Failures. Complete 3 Successful Deliveries To Restore COD.';
  end if;
  return new;
end;
$$;
revoke all on function public.enforce_customer_cod_trust_guard() from public, anon, authenticated;
drop trigger if exists orders_customer_cod_trust_guard on public.orders;
create trigger orders_customer_cod_trust_guard
before insert on public.orders
for each row execute function public.enforce_customer_cod_trust_guard();

create or replace function public.enforce_seller_order_intake_trust_guard()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
  if public.seller_order_intake_restricted(new.seller_id) then
    raise exception 'This seller is temporarily unable to accept new orders while completing verified performance recovery.';
  end if;
  return new;
end;
$$;
revoke all on function public.enforce_seller_order_intake_trust_guard() from public, anon, authenticated;
drop trigger if exists order_items_seller_trust_guard on public.order_items;
create trigger order_items_seller_trust_guard
before insert on public.order_items
for each row execute function public.enforce_seller_order_intake_trust_guard();

-- Verified marketplace trust events. Only an administrator can add an event.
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
    or (subject_type='seller' and event_code in ('seller_wrong_item','seller_quality_failure','seller_no_dispatch'))
  )
);
create index if not exists marketplace_trust_events_subject_recent_idx
  on public.marketplace_trust_events(subject_type,subject_id,created_at desc);
alter table public.marketplace_trust_events enable row level security;
revoke all on public.marketplace_trust_events from anon, authenticated;

create or replace function public.admin_record_marketplace_trust_event(
  p_subject_type text,p_subject_id uuid,p_order_id uuid,p_event_code text,p_reason text,p_evidence_ref text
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
    if p_event_code not in ('customer_cod_refusal','customer_unavailable')
      or not exists(select 1 from public.orders where id=p_order_id and customer_id=p_subject_id and payment_method='cod') then
      raise exception 'Customer event must reference their COD order';
    end if;
  else
    if p_event_code not in ('seller_wrong_item','seller_quality_failure','seller_no_dispatch')
      or not exists(select 1 from public.order_items where order_id=p_order_id and seller_id=p_subject_id) then
      raise exception 'Seller event must reference an order containing that seller';
    end if;
  end if;
  insert into public.marketplace_trust_events(subject_type,subject_id,order_id,event_code,reason,evidence_ref,created_by)
  values(p_subject_type,p_subject_id,p_order_id,p_event_code,trim(p_reason),trim(p_evidence_ref),auth.uid())
  on conflict(subject_type,order_id,event_code) do nothing returning id into v_id;
  if v_id is null then
    select id into v_id from public.marketplace_trust_events
    where subject_type=p_subject_type and order_id=p_order_id and event_code=p_event_code;
  end if;
  return v_id;
end;
$$;
revoke all on function public.admin_record_marketplace_trust_event(text,uuid,uuid,text,text,text) from public,anon;
grant execute on function public.admin_record_marketplace_trust_event(text,uuid,uuid,text,text,text) to authenticated;

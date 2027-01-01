create or replace function public.order_has_courier_handover(p_order_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  v_uid uuid := auth.uid();
begin
  if p_order_id is null or v_uid is null then
    return true;
  end if;

  if not exists (
    select 1 from public.orders o where o.id=p_order_id and o.customer_id=v_uid
  ) and not exists (
    select 1 from public.profiles p where p.id=v_uid and p.role='admin'
  ) then
    return true;
  end if;

  return exists (
    select 1
    from public.shiprocket_shipments s
    where s.order_id=p_order_id
      and (
        lower(replace(replace(coalesce(s.current_status,''),'_',' '),'-',' '))
          ~ '(picked[[:space:]]*up|in[[:space:]]*transit|out[[:space:]]*for[[:space:]]*delivery|delivered)'
        or lower(coalesce(s.pickup_status,'')) in ('picked_up','picked up','completed')
      )
  );
end;
$function$;

create or replace function public.prevent_cancellation_after_courier_handover()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if lower(coalesce(new.status::text,''))='cancelled'
     and lower(coalesce(old.status::text,''))<>'cancelled'
     and exists (
       select 1 from public.shiprocket_shipments s
       where s.order_id=old.id
         and (
           lower(replace(replace(coalesce(s.current_status,''),'_',' '),'-',' '))
             ~ '(picked[[:space:]]*up|in[[:space:]]*transit|out[[:space:]]*for[[:space:]]*delivery|delivered)'
           or lower(coalesce(s.pickup_status,'')) in ('picked_up','picked up','completed')
         )
     ) then
    raise exception 'Order cannot be cancelled after the parcel has been handed over to the delivery partner.';
  end if;
  return new;
end;
$function$;

revoke all on function public.order_has_courier_handover(uuid) from public;
revoke all on function public.order_has_courier_handover(uuid) from anon;
grant execute on function public.order_has_courier_handover(uuid) to authenticated, service_role;

-- Fix enum/text comparison in the cancellation handover guard.
-- order_status is an enum; coalesce(enum, '') attempts to cast the empty
-- string to the enum and raises 22P02 during every order status update.
CREATE OR REPLACE FUNCTION public.prevent_cancellation_after_courier_handover()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
begin
  if lower(coalesce(new.status::text, '')) = 'cancelled'
     and lower(coalesce(old.status::text, '')) <> 'cancelled'
     and public.order_has_courier_handover(old.id) then
    raise exception 'Order cannot be cancelled after the parcel has been handed over to the delivery partner.';
  end if;
  return new;
end;
$function$;

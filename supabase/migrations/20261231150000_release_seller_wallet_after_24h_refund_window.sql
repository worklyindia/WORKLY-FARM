-- Shorten seller sale protection hold to the customer's 24-hour post-delivery refund window.
-- Refund requests change hold status to refund_requested, which the release job deliberately skips.
do $migration$
declare v_definition text;
begin
  v_definition := pg_get_functiondef('public.settle_seller_wallet_for_shipment(uuid,numeric)'::regprocedure);
  if position('interval ''10 days''' in v_definition) > 0 then
    v_definition := replace(v_definition, 'interval ''10 days''', 'interval ''24 hours''');
    execute v_definition;
  elsif position('interval ''24 hours''' in v_definition) = 0 then
    raise exception 'Unexpected seller shipment settlement function; refusing unsafe replacement';
  end if;
end;
$migration$;

update public.seller_wallet_holds
set release_at = delivered_at + interval '24 hours',
    updated_at = now()
where status = 'held'
  and delivered_at is not null
  and release_at is distinct from delivered_at + interval '24 hours';

comment on column public.seller_wallet_holds.release_at is
'Available-balance release deadline: 24 hours after delivery. A customer refund request changes status to refund_requested and prevents automatic release while return/refund is pending.';

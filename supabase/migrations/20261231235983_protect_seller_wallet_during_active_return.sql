-- Keep seller funds locked while an approved/requested customer return is waiting for reverse courier handover.
-- A rejected/cancelled return restores the original release schedule; the release worker can then release an expired hold.
create or replace function public.protect_seller_wallet_for_active_return()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if lower(coalesce(new.status,'')) in (
    'requested','approved','pickup_scheduled','picked_up','received','refund_pending'
  ) then
    update public.seller_wallet_holds
       set status='refund_requested', updated_at=now()
     where order_id=new.order_id
       and status in ('held','in_transit');
  elsif lower(coalesce(new.status,'')) in ('rejected','cancelled','closed') then
    update public.seller_wallet_holds
       set status='held', updated_at=now()
     where order_id=new.order_id
       and status='refund_requested';
  end if;
  return new;
end;
$function$;

drop trigger if exists trg_protect_seller_wallet_for_active_return on public.return_requests;
create trigger trg_protect_seller_wallet_for_active_return
after insert or update of status on public.return_requests
for each row
execute function public.protect_seller_wallet_for_active_return();

revoke all on function public.protect_seller_wallet_for_active_return() from public, anon, authenticated;
grant execute on function public.protect_seller_wallet_for_active_return() to service_role;

comment on function public.protect_seller_wallet_for_active_return() is
'Locks seller hold funds while a customer return is active; restores held status after rejection/cancellation so the normal 24-hour release worker can proceed.';

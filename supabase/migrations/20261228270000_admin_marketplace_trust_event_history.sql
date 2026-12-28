-- Admin-only, read-only history for verified marketplace moderation events.
create or replace function public.admin_list_marketplace_trust_events()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare v_events jsonb;
begin
  if auth.uid() is null or not exists (
    select 1 from public.profiles where id = auth.uid() and role = 'admin'
  ) then
    raise exception 'Admin access required';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', e.id,
    'subject_type', e.subject_type,
    'subject_id', e.subject_id,
    'subject_name', case when e.subject_type = 'customer'
      then coalesce(p.full_name, p.phone, e.subject_id::text)
      else coalesce(s.store_name, e.subject_id::text) end,
    'order_id', e.order_id,
    'order_status', o.status,
    'event_code', e.event_code,
    'reason', e.reason,
    'evidence_ref', e.evidence_ref,
    'created_at', e.created_at
  ) order by e.created_at desc), '[]'::jsonb)
  into v_events
  from public.marketplace_trust_events e
  left join public.profiles p on e.subject_type = 'customer' and p.id = e.subject_id
  left join public.seller_profiles s on e.subject_type = 'seller' and s.id = e.subject_id
  left join public.orders o on o.id = e.order_id;

  return v_events;
end;
$$;

revoke all on function public.admin_list_marketplace_trust_events() from public, anon;
grant execute on function public.admin_list_marketplace_trust_events() to authenticated;

-- Admin-only read access to the verified marketplace moderation audit ledger.
-- RLS keeps the table private to authenticated users with the admin role.
grant select on public.marketplace_trust_events to authenticated;

drop policy if exists admin_select_marketplace_trust_events on public.marketplace_trust_events;
create policy admin_select_marketplace_trust_events
on public.marketplace_trust_events
for select
to authenticated
using (
  exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role = 'admin'
  )
);

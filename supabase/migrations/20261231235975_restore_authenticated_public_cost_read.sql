drop policy if exists "Admins read shared delivery cost settings" on public.shared_delivery_cost_settings;
drop policy if exists "Authenticated read enabled shared delivery cost settings or admin" on public.shared_delivery_cost_settings;
create policy "Authenticated read enabled shared delivery cost settings or admin"
on public.shared_delivery_cost_settings
for select to authenticated
using (is_enabled = true or private.is_admin_user());

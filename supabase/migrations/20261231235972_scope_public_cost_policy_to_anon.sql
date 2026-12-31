drop policy if exists "Public read enabled shared delivery cost split" on public.shared_delivery_cost_settings;
create policy "Public read enabled shared delivery cost split"
on public.shared_delivery_cost_settings
for select to anon
using (is_enabled = true);

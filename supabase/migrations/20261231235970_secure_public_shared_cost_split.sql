drop policy if exists "Public read enabled shared delivery cost split" on public.shared_delivery_cost_settings;
create policy "Public read enabled shared delivery cost split"
on public.shared_delivery_cost_settings
for select to anon, authenticated
using (is_enabled = true);

create or replace function public.get_shared_cost_split()
returns table(customer_percent numeric, seller_percent numeric, workly_mart_percent numeric)
language sql
stable
security invoker
set search_path = ''
as $function$
  select s.customer_percent, s.seller_percent, s.workly_mart_percent
  from public.shared_delivery_cost_settings s
  where s.id = 1 and s.is_enabled = true
  limit 1;
$function$;

revoke all on function public.get_shared_cost_split() from public;
grant execute on function public.get_shared_cost_split() to anon, authenticated;

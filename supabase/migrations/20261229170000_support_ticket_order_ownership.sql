drop policy if exists customer_support_requests_insert_own on public.customer_support_requests;
create policy customer_support_requests_insert_own
on public.customer_support_requests
for insert to authenticated
with check (
  customer_id = auth.uid()
  and status = 'open'
  and admin_response is null
  and resolved_at is null
  and (
    order_id is null
    or exists (
      select 1
      from public.orders o
      where o.id = customer_support_requests.order_id
        and o.customer_id = auth.uid()
    )
  )
);

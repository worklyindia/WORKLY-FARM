do $$
declare
  r record;
  v_sql text;
begin
  for r in
    select schemaname, tablename, policyname, qual, with_check
    from pg_policies
    where schemaname='public'
      and (
        tablename='customer_support_requests'
        or (tablename='orders' and policyname='Customers create own orders')
        or tablename='product_favorites'
        or (tablename='product_reviews' and policyname='Customers delete their own product reviews')
        or tablename='seller_fulfillment_charges'
        or tablename='seller_wallet_pending_sales_events'
        or tablename='shiprocket_returns'
      )
      and (coalesce(qual,'') like '%auth.uid()%' or coalesce(with_check,'') like '%auth.uid()%')
  loop
    v_sql := format('alter policy %I on %I.%I', r.policyname, r.schemaname, r.tablename);
    if r.qual is not null then
      v_sql := v_sql || format(' using (%s)', replace(r.qual, 'auth.uid()', '(select auth.uid())'));
    end if;
    if r.with_check is not null then
      v_sql := v_sql || format(' with check (%s)', replace(r.with_check, 'auth.uid()', '(select auth.uid())'));
    end if;
    execute v_sql;
  end loop;
end $$;

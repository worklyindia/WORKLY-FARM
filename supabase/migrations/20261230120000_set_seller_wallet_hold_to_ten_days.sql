do $$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.settle_seller_wallet_for_shipment(uuid,numeric)'::regprocedure);
  v_def := replace(v_def, 'interval ''24 hours''', 'interval ''10 days''');
  if v_def = pg_get_functiondef('public.settle_seller_wallet_for_shipment(uuid,numeric)'::regprocedure) then
    raise exception 'Expected 24-hour hold expression not found';
  end if;
  execute v_def;
end $$;

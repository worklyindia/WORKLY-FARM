DO $$
DECLARE
  r record;
  column_list text;
BEGIN
  FOR r IN
    SELECT table_name
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_type = 'BASE TABLE'
      AND table_name NOT IN (
        'business_identity_public',
        'categories',
        'product_reviews',
        'products',
        'seller_profiles',
        'shared_delivery_cost_settings'
      )
  LOOP
    SELECT string_agg(quote_ident(column_name), ', ' ORDER BY ordinal_position)
      INTO column_list
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = r.table_name;

    EXECUTE format('REVOKE ALL PRIVILEGES ON TABLE public.%I FROM anon', r.table_name);

    IF column_list IS NOT NULL THEN
      EXECUTE format(
        'REVOKE ALL PRIVILEGES (%s) ON TABLE public.%I FROM anon',
        column_list,
        r.table_name
      );
    END IF;
  END LOOP;
END
$$;

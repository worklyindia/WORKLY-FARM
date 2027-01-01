do $$
declare
  g record;
  v_policy_name text;
  v_using text;
  v_check text;
  v_new_name text;
  v_sql text;
begin
  for g in
    select schemaname, tablename, cmd, roles,
           array_agg(policyname order by policyname) as policy_names,
           string_agg('(' || qual || ')', ' OR ' order by policyname) filter (where qual is not null) as using_expr,
           string_agg('(' || coalesce(with_check, qual) || ')', ' OR ' order by policyname)
             filter (where coalesce(with_check, qual) is not null) as check_expr
    from pg_policies
    where schemaname='public' and permissive='PERMISSIVE' and cmd <> 'ALL'
    group by schemaname, tablename, cmd, roles
    having count(*) > 1
  loop
    v_using := g.using_expr;
    v_check := g.check_expr;
    v_new_name := left('merged_' || g.tablename || '_' || lower(g.cmd), 60);

    foreach v_policy_name in array g.policy_names loop
      execute format('drop policy if exists %I on %I.%I', v_policy_name, g.schemaname, g.tablename);
    end loop;

    v_sql := format('create policy %I on %I.%I for %s to %s',
      v_new_name, g.schemaname, g.tablename, g.cmd, array_to_string(g.roles, ', '));
    if v_using is not null and g.cmd in ('SELECT','UPDATE','DELETE') then
      v_sql := v_sql || format(' using (%s)', v_using);
    end if;
    if v_check is not null and g.cmd in ('INSERT','UPDATE') then
      v_sql := v_sql || format(' with check (%s)', v_check);
    end if;
    execute v_sql;
  end loop;
end $$;

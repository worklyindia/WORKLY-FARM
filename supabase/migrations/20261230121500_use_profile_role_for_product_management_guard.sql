create or replace function public.guard_workly_managed_product_edits()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_is_admin boolean := false;
  v_owner_user_id uuid;
begin
  select exists(
    select 1 from public.profiles p
    where p.id = auth.uid() and p.role = 'admin'::marketplace_role
  ) into v_is_admin;
  if v_is_admin then return new; end if;
  select sp.user_id into v_owner_user_id
  from public.seller_profiles sp where sp.id = old.seller_id;
  if old.management_mode = 'workly_mart'
     and auth.uid() is not null and auth.uid() = v_owner_user_id then
    raise exception 'This product is managed by Workly Mart. Contact Workly Mart Support for changes.'
      using errcode = '42501';
  end if;
  if new.management_mode is distinct from old.management_mode then
    raise exception 'Only Workly Mart administrators can change product management mode.'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

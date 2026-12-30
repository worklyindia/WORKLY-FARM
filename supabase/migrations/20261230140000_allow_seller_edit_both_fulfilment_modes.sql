create or replace function public.guard_workly_managed_product_edits()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $function$
declare
  v_is_admin boolean := false;
  v_owner_user_id uuid;
begin
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid() and p.role = 'admin'::marketplace_role
  ) into v_is_admin;

  if v_is_admin then
    return new;
  end if;

  select sp.user_id into v_owner_user_id
  from public.seller_profiles sp
  where sp.id = old.seller_id;

  if auth.uid() is null or auth.uid() <> v_owner_user_id then
    raise exception 'Only the product owner can edit this product.'
      using errcode = '42501';
  end if;

  if new.seller_id is distinct from old.seller_id then
    raise exception 'A seller cannot transfer product ownership.'
      using errcode = '42501';
  end if;

  if new.management_mode is distinct from old.management_mode then
    raise exception 'Only Workly Mart administrators can change product fulfilment mode.'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;

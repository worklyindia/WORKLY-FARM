alter table public.products
  add column if not exists management_mode text not null default 'seller'
  check (management_mode in ('seller','workly_mart'));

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
  begin
    v_is_admin := coalesce(private.is_admin_user(), false);
  exception when undefined_function then
    v_is_admin := false;
  end;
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

drop trigger if exists guard_workly_managed_product_edits on public.products;
create trigger guard_workly_managed_product_edits
before update on public.products
for each row execute function public.guard_workly_managed_product_edits();

revoke all on function public.guard_workly_managed_product_edits() from public, anon, authenticated;

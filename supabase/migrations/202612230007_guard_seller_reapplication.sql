revoke update on public.seller_profiles from authenticated;
grant update (store_name,owner_name,state,district,address,logo_url,verification_status) on public.seller_profiles to authenticated;

create or replace function public.guard_seller_lifecycle_fields()
returns trigger language plpgsql set search_path=public as $$
begin
  if current_user='postgres' then return new; end if;
  if not exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin') then
    if new.verification_status is distinct from old.verification_status
      or new.is_suspended is distinct from old.is_suspended
      or new.suspended_at is distinct from old.suspended_at
      or new.reapply_after is distinct from old.reapply_after then
      raise exception 'Seller lifecycle status can only be changed by marketplace administration';
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists guard_seller_lifecycle_fields on public.seller_profiles;
create trigger guard_seller_lifecycle_fields before update on public.seller_profiles
for each row execute function public.guard_seller_lifecycle_fields();
revoke all on function public.guard_seller_lifecycle_fields() from public,anon,authenticated;

create or replace function public.request_seller_reapplication(
  p_store_name text,p_owner_name text,p_state text,p_district text,p_address text
) returns uuid language plpgsql security definer set search_path=public as $$
declare v_user uuid:=auth.uid(); v_id uuid;
begin
  if v_user is null then raise exception 'Sign in required'; end if;
  select id into v_id from public.seller_profiles where user_id=v_user for update;
  if v_id is null then
    insert into public.seller_profiles(user_id,store_name,owner_name,state,district,address)
    values(v_user,p_store_name,p_owner_name,p_state,p_district,p_address) returning id into v_id;
  else
    if exists(select 1 from public.seller_profiles where id=v_id and is_suspended and reapply_after>now()) then
      raise exception 'Seller re-application is locked for 30 days';
    end if;
    update public.seller_profiles set store_name=p_store_name,owner_name=p_owner_name,state=p_state,district=p_district,address=p_address,
      verification_status='pending',is_suspended=false,suspended_at=null,reapply_after=null where id=v_id;
  end if;
  return v_id;
end;
$$;
revoke all on function public.request_seller_reapplication(text,text,text,text,text) from public,anon;
grant execute on function public.request_seller_reapplication(text,text,text,text,text) to authenticated;

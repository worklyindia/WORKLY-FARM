create or replace function public.request_seller_reapplication(
 p_store_name text,p_owner_name text,p_state text,p_district text,p_address text
) returns uuid language plpgsql security definer set search_path=public as $$
declare v_user uuid:=auth.uid(); v_id uuid; v_status text; v_suspended boolean; v_until timestamptz;
begin
 if v_user is null then raise exception 'Sign in required'; end if;
 select id,verification_status,is_suspended,reapply_after into v_id,v_status,v_suspended,v_until
 from public.seller_profiles where user_id=v_user for update;
 if v_id is null then
   insert into public.seller_profiles(user_id,store_name,owner_name,state,district,address)
   values(v_user,p_store_name,p_owner_name,p_state,p_district,p_address) returning id into v_id;
 else
   if v_status='approved' and not v_suspended then raise exception 'Your seller account is already active'; end if;
   if v_status='pending' and not v_suspended then raise exception 'Your seller application is already under review'; end if;
   if v_suspended and v_until>now() then raise exception 'Seller re-application is locked for 30 days'; end if;
   update public.seller_profiles set store_name=p_store_name,owner_name=p_owner_name,state=p_state,district=p_district,address=p_address,
     verification_status='pending',is_suspended=false,suspended_at=null,reapply_after=null where id=v_id;
 end if;
 return v_id;
end; $$;
revoke all on function public.request_seller_reapplication(text,text,text,text,text) from public,anon;
grant execute on function public.request_seller_reapplication(text,text,text,text,text) to authenticated;

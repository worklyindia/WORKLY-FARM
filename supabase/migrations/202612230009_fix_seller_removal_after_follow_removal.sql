create or replace function public.admin_remove_seller(p_seller_id uuid)
returns timestamptz language plpgsql security definer set search_path=public as $$
declare v_until timestamptz:=now()+interval '30 days';
begin
 if not exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin') then raise exception 'Admin access required'; end if;
 update public.seller_profiles set is_suspended=true,suspended_at=now(),reapply_after=v_until,verification_status='rejected' where id=p_seller_id;
 if not found then raise exception 'Seller not found'; end if;
 update public.products set status='archived' where seller_id=p_seller_id;
 return v_until;
end; $$;
revoke all on function public.admin_remove_seller(uuid) from public,anon;
grant execute on function public.admin_remove_seller(uuid) to authenticated;

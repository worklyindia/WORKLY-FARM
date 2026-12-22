-- Tighten proof-file access and add admin return workflow.
drop policy if exists "Customer partner admin read delivery proof files" on storage.objects;
create policy "Customer partner admin read delivery proof files" on storage.objects
for select to authenticated using (
  bucket_id='delivery-proofs' and exists (
    select 1 from public.delivery_proofs proof
    left join public.delivery_partner_profiles dp on dp.id=proof.partner_id
    where (proof.photo_path=name or proof.signature_path=name)
      and (
        exists (select 1 from public.orders o where o.id=proof.order_id and o.customer_id=(select auth.uid()))
        or dp.user_id=(select auth.uid())
        or exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin')
      )
  )
);

create or replace function public.update_delivery_assignment(
  p_assignment_id uuid, p_status text, p_proof_note text default null
) returns void language plpgsql security definer set search_path=''
as $$
declare v_partner uuid; v_current text; v_order uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_status not in ('picked_up','out_for_delivery','delivered','failed') then
    raise exception 'Invalid delivery status';
  end if;
  select da.partner_id, da.status, da.order_id into v_partner, v_current, v_order
  from public.delivery_assignments da
  join public.delivery_partner_profiles dp on dp.id=da.partner_id
  where da.id=p_assignment_id and dp.user_id=auth.uid() and dp.verification_status='approved'
  for update of da;
  if v_partner is null then raise exception 'Assigned delivery not found'; end if;
  if not (
    (v_current='assigned' and p_status in ('picked_up','failed'))
    or (v_current='picked_up' and p_status in ('out_for_delivery','failed'))
    or (v_current='out_for_delivery' and p_status in ('delivered','failed'))
  ) then raise exception 'Invalid delivery transition: % to %',v_current,p_status; end if;
  if p_status='delivered' and not exists (
    select 1 from public.delivery_proofs dp where dp.assignment_id=p_assignment_id
  ) then raise exception 'Photo proof and recipient details are required before delivery completion'; end if;
  update public.delivery_assignments set status=p_status,updated_at=now(),
    proof_note=case when p_proof_note is not null then nullif(trim(p_proof_note),'') else proof_note end
    where id=p_assignment_id;
  if p_status='delivered' then update public.orders set status='delivered' where id=v_order; end if;
end $$;
revoke all on function public.update_delivery_assignment(uuid,text,text) from public,anon;
grant execute on function public.update_delivery_assignment(uuid,text,text) to authenticated;

create or replace function public.admin_review_return_request(
  p_request_id uuid, p_status text, p_admin_note text default null
) returns void language plpgsql security definer set search_path=''
as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.profiles where id=auth.uid() and role='admin'
  ) then raise exception 'Admin access required'; end if;
  if p_status not in ('approved','rejected','pickup_scheduled','received','refund_pending','closed') then
    raise exception 'Invalid return status';
  end if;
  update public.return_requests set status=p_status,admin_note=nullif(trim(p_admin_note),''),
    updated_at=now() where id=p_request_id;
  if not found then raise exception 'Return request not found'; end if;
end $$;
revoke all on function public.admin_review_return_request(uuid,text,text) from public,anon;
grant execute on function public.admin_review_return_request(uuid,text,text) to authenticated;

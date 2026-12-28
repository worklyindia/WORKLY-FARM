drop policy if exists "Sellers upload into own product folder" on storage.objects;
create policy "Sellers upload into own product folder"
on storage.objects for insert to authenticated
with check (
  bucket_id='product-images'
  and (storage.foldername(name))[1]=(select auth.uid())::text
  and (
    exists(select 1 from public.seller_profiles s where s.user_id=(select auth.uid()) and s.verification_status='approved' and not s.is_suspended)
    or exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin')
  )
);

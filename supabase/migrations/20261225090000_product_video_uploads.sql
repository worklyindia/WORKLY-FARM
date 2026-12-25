alter table public.products add column if not exists video_url text;

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('product-videos','product-videos',true,52428800,array['video/mp4','video/quicktime','video/webm'])
on conflict (id) do update set public=excluded.public,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "Anyone can view product videos" on storage.objects;
create policy "Anyone can view product videos" on storage.objects for select to anon,authenticated using(bucket_id='product-videos');

drop policy if exists "Sellers upload own product videos" on storage.objects;
create policy "Sellers upload own product videos" on storage.objects for insert to authenticated with check(
 bucket_id='product-videos' and (storage.foldername(name))[1]=(select auth.uid())::text
 and exists(select 1 from public.seller_profiles s where s.user_id=(select auth.uid()) and s.verification_status='approved')
);

drop policy if exists "Sellers delete own product videos" on storage.objects;
create policy "Sellers delete own product videos" on storage.objects for delete to authenticated using(bucket_id='product-videos' and (storage.foldername(name))[1]=(select auth.uid())::text);

-- Secure image uploads: only the authenticated Edge Function may write media.
create table if not exists public.media_upload_daily_usage (
  user_id uuid not null references auth.users(id) on delete cascade,
  usage_date date not null default (timezone('utc', now())::date),
  upload_count integer not null default 0 check (upload_count >= 0),
  primary key (user_id, usage_date)
);
alter table public.media_upload_daily_usage enable row level security;
revoke all on public.media_upload_daily_usage from anon, authenticated;
grant all on public.media_upload_daily_usage to service_role;

create or replace function public.consume_media_upload_quota(p_user_id uuid, p_daily_limit integer default 20)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare v_count integer;
begin
  if p_user_id is null or p_daily_limit < 1 or p_daily_limit > 100 then
    raise exception 'invalid media upload quota request';
  end if;
  insert into public.media_upload_daily_usage(user_id, usage_date, upload_count)
  values (p_user_id, timezone('utc', now())::date, 1)
  on conflict (user_id, usage_date) do update
    set upload_count = public.media_upload_daily_usage.upload_count + 1
    where public.media_upload_daily_usage.upload_count < p_daily_limit
  returning upload_count into v_count;
  return v_count is not null;
end;
$$;
revoke all on function public.consume_media_upload_quota(uuid, integer) from public, anon, authenticated;
grant execute on function public.consume_media_upload_quota(uuid, integer) to service_role;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('product-images', 'product-images', true, 8388608, array['image/jpeg'])
on conflict (id) do update set public = true, file_size_limit = 8388608, allowed_mime_types = array['image/jpeg'];

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('profile-avatars', 'profile-avatars', false, 8388608, array['image/jpeg'])
on conflict (id) do update set public = false, file_size_limit = 8388608, allowed_mime_types = array['image/jpeg'];

-- Convert existing public avatar URLs to object paths so app clients can create owner-scoped signed URLs.
update public.profiles
set avatar_url = regexp_replace(
  split_part(avatar_url, '?', 1),
  '^https?://[^/]+/storage/v1/object/public/profile-avatars/',
  ''
)
where avatar_url like '%/storage/v1/object/public/profile-avatars/%';

-- Remove every direct-write policy; clients must use secure-media-upload.
drop policy if exists "Sellers upload into own product folder" on storage.objects;
drop policy if exists "Sellers update own product images" on storage.objects;
drop policy if exists "Users upload own profile avatar" on storage.objects;
drop policy if exists "Users update own profile avatar" on storage.objects;
drop policy if exists "Admins upload category logos" on storage.objects;
drop policy if exists "Sellers upload own product videos" on storage.objects;
drop policy if exists "Assigned partners upload delivery proof files" on storage.objects;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('delivery-proofs', 'delivery-proofs', false, 8388608, array['image/jpeg'])
on conflict (id) do update set public = false, file_size_limit = 8388608, allowed_mime_types = array['image/jpeg'];

drop policy if exists "Users read own profile avatar" on storage.objects;
create policy "Users read own profile avatar"
on storage.objects for select to authenticated
using (bucket_id = 'profile-avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "Users delete own profile avatar" on storage.objects;
create policy "Users delete own profile avatar"
on storage.objects for delete to authenticated
using (bucket_id = 'profile-avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "Sellers delete own product images" on storage.objects;
create policy "Sellers delete own product images"
on storage.objects for delete to authenticated
using (bucket_id = 'product-images' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- Legacy video objects remain readable for old listings, but all new direct video writes are disabled.

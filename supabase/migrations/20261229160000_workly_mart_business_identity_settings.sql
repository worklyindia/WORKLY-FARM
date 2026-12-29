create table if not exists public.business_identity_settings (
  id smallint primary key default 1 check (id = 1),
  business_name text not null default 'Workly Mart',
  business_type text not null default 'Proprietorship',
  proprietor_name text not null default 'Gohil Vishalbhai Muljibhai',
  official_address text,
  customer_care_email text,
  customer_care_phone text,
  grievance_officer_name text,
  grievance_officer_designation text,
  grievance_officer_email text,
  grievance_officer_phone text,
  website_deployment_verified boolean not null default false,
  policy_links_verified boolean not null default false,
  legal_review_status text not null default 'pending' check (legal_review_status in ('pending','in_review','approved')),
  legal_review_notes text,
  legal_reviewed_at timestamptz,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);
alter table public.business_identity_settings enable row level security;
drop policy if exists "Public can read business identity" on public.business_identity_settings;
create policy "Public can read business identity" on public.business_identity_settings for select to anon using (true);
drop policy if exists "Admins read business identity settings" on public.business_identity_settings;
create policy "Admins read business identity settings" on public.business_identity_settings for select to authenticated using (private.is_admin_user());
drop policy if exists "Admins insert business identity" on public.business_identity_settings;
create policy "Admins insert business identity" on public.business_identity_settings for insert to authenticated with check (private.is_admin_user());
drop policy if exists "Admins update business identity" on public.business_identity_settings;
create policy "Admins update business identity" on public.business_identity_settings for update to authenticated using (private.is_admin_user()) with check (private.is_admin_user());
revoke all on table public.business_identity_settings from anon, public;
grant select on public.business_identity_settings to authenticated;
grant select (
 business_name,business_type,proprietor_name,website_url,support_hours,official_address,
 customer_care_email,customer_care_phone,grievance_officer_name,grievance_officer_designation,
 grievance_officer_email,grievance_officer_phone,gstin,msme_registration_number,
 fssai_license_number,gstin_verified,msme_verified,fssai_verified,updated_at
) on public.business_identity_settings to anon;
grant insert, update on public.business_identity_settings to authenticated;
insert into public.business_identity_settings (id) values (1) on conflict (id) do nothing;
create or replace function public.set_business_identity_updated_at()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  new.updated_by := (select auth.uid());
  return new;
end;
$$;
drop trigger if exists business_identity_settings_updated_at on public.business_identity_settings;
create trigger business_identity_settings_updated_at before update on public.business_identity_settings for each row execute function public.set_business_identity_updated_at();

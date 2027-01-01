drop view if exists public.business_identity_public;

create table if not exists public.business_identity_public (
 id smallint primary key check (id = 1),
 business_name text not null,
 business_type text not null,
 proprietor_name text not null,
 website_url text,
 support_hours text,
 official_address text,
 customer_care_email text,
 customer_care_phone text,
 grievance_officer_name text,
 grievance_officer_designation text,
 grievance_officer_email text,
 grievance_officer_phone text,
 gstin text,
 msme_registration_number text,
 fssai_license_number text,
 gstin_verified boolean not null default false,
 msme_verified boolean not null default false,
 fssai_verified boolean not null default false,
 updated_at timestamptz not null default now()
);

alter table public.business_identity_public enable row level security;
drop policy if exists "Public can read business identity public profile" on public.business_identity_public;
create policy "Public can read business identity public profile"
on public.business_identity_public
for select
to anon, authenticated
using (id = 1);
revoke all on table public.business_identity_public from public;
grant select on table public.business_identity_public to anon, authenticated;

create or replace function public.sync_business_identity_public_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
 insert into public.business_identity_public (
  id,business_name,business_type,proprietor_name,website_url,support_hours,official_address,
  customer_care_email,customer_care_phone,grievance_officer_name,grievance_officer_designation,
  grievance_officer_email,grievance_officer_phone,gstin,msme_registration_number,
  fssai_license_number,gstin_verified,msme_verified,fssai_verified,updated_at
 ) values (
  new.id,new.business_name,new.business_type,new.proprietor_name,new.website_url,new.support_hours,new.official_address,
  new.customer_care_email,new.customer_care_phone,new.grievance_officer_name,new.grievance_officer_designation,
  new.grievance_officer_email,new.grievance_officer_phone,new.gstin,new.msme_registration_number,
  new.fssai_license_number,new.gstin_verified,new.msme_verified,new.fssai_verified,new.updated_at
 )
 on conflict (id) do update set
  business_name=excluded.business_name,business_type=excluded.business_type,
  proprietor_name=excluded.proprietor_name,website_url=excluded.website_url,
  support_hours=excluded.support_hours,official_address=excluded.official_address,
  customer_care_email=excluded.customer_care_email,customer_care_phone=excluded.customer_care_phone,
  grievance_officer_name=excluded.grievance_officer_name,
  grievance_officer_designation=excluded.grievance_officer_designation,
  grievance_officer_email=excluded.grievance_officer_email,
  grievance_officer_phone=excluded.grievance_officer_phone,gstin=excluded.gstin,
  msme_registration_number=excluded.msme_registration_number,
  fssai_license_number=excluded.fssai_license_number,
  gstin_verified=excluded.gstin_verified,msme_verified=excluded.msme_verified,
  fssai_verified=excluded.fssai_verified,updated_at=excluded.updated_at;
 return new;
end;
$$;
revoke all on function public.sync_business_identity_public_profile() from public, anon, authenticated;

drop trigger if exists business_identity_public_profile_sync on public.business_identity_settings;
create trigger business_identity_public_profile_sync
after insert or update on public.business_identity_settings
for each row execute function public.sync_business_identity_public_profile();

insert into public.business_identity_public (
 id,business_name,business_type,proprietor_name,website_url,support_hours,official_address,
 customer_care_email,customer_care_phone,grievance_officer_name,grievance_officer_designation,
 grievance_officer_email,grievance_officer_phone,gstin,msme_registration_number,
 fssai_license_number,gstin_verified,msme_verified,fssai_verified,updated_at
)
select id,business_name,business_type,proprietor_name,website_url,support_hours,official_address,
 customer_care_email,customer_care_phone,grievance_officer_name,grievance_officer_designation,
 grievance_officer_email,grievance_officer_phone,gstin,msme_registration_number,
 fssai_license_number,gstin_verified,msme_verified,fssai_verified,updated_at
from public.business_identity_settings
where id=1
on conflict (id) do update set
 business_name=excluded.business_name,business_type=excluded.business_type,
 proprietor_name=excluded.proprietor_name,website_url=excluded.website_url,
 support_hours=excluded.support_hours,official_address=excluded.official_address,
 customer_care_email=excluded.customer_care_email,customer_care_phone=excluded.customer_care_phone,
 grievance_officer_name=excluded.grievance_officer_name,
 grievance_officer_designation=excluded.grievance_officer_designation,
 grievance_officer_email=excluded.grievance_officer_email,
 grievance_officer_phone=excluded.grievance_officer_phone,gstin=excluded.gstin,
 msme_registration_number=excluded.msme_registration_number,
 fssai_license_number=excluded.fssai_license_number,
 gstin_verified=excluded.gstin_verified,msme_verified=excluded.msme_verified,
 fssai_verified=excluded.fssai_verified,updated_at=excluded.updated_at;

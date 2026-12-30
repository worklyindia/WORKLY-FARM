drop policy if exists "Public can read business identity" on public.business_identity_settings;
create policy "Public can read business identity"
on public.business_identity_settings
for select
to anon
using (id = 1);

create or replace view public.business_identity_public
with (security_invoker = true)
as
select
 business_name,
 business_type,
 proprietor_name,
 website_url,
 support_hours,
 official_address,
 customer_care_email,
 customer_care_phone,
 grievance_officer_name,
 grievance_officer_designation,
 grievance_officer_email,
 grievance_officer_phone,
 gstin,
 msme_registration_number,
 fssai_license_number,
 gstin_verified,
 msme_verified,
 fssai_verified,
 updated_at
from public.business_identity_settings
where id = 1;

grant select on public.business_identity_public to anon, authenticated;

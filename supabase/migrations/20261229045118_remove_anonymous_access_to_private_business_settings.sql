drop policy if exists "Public can read business identity" on public.business_identity_settings;
revoke select (
 business_name,business_type,proprietor_name,website_url,support_hours,official_address,
 customer_care_email,customer_care_phone,grievance_officer_name,grievance_officer_designation,
 grievance_officer_email,grievance_officer_phone,gstin,msme_registration_number,
 fssai_license_number,gstin_verified,msme_verified,fssai_verified,updated_at
) on public.business_identity_settings from anon;

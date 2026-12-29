alter table public.business_identity_settings
 add column if not exists footer_policy_links_verified boolean not null default false,
 add column if not exists seller_disclosures_verified boolean not null default false,
 add column if not exists seller_agreements_verified boolean not null default false,
 add column if not exists product_compliance_reviewed boolean not null default false,
 add column if not exists razorpay_checkout_tested boolean not null default false,
 add column if not exists razorpay_webhook_verified boolean not null default false,
 add column if not exists razorpay_refund_tested boolean not null default false,
 add column if not exists delivery_api_tested boolean not null default false,
 add column if not exists delivery_tracking_tested boolean not null default false,
 add column if not exists reverse_pickup_tested boolean not null default false,
 add column if not exists cod_settlement_reconciled boolean not null default false,
 add column if not exists ranking_disclosures_published boolean not null default false,
 add column if not exists sponsored_labels_verified boolean not null default false,
 add column if not exists discount_price_audit_verified boolean not null default false,
 add column if not exists dark_pattern_audit_verified boolean not null default false,
 add column if not exists annual_audit_certificate_published boolean not null default false,
 add column if not exists nch_partner_status text not null default 'pending' check (nch_partner_status in ('pending','in_progress','active')),
 add column if not exists seller_invoice_name_format_verified boolean not null default false,
 add column if not exists dpdp_notice_consent_reviewed boolean not null default false,
 add column if not exists website_url text,
 add column if not exists support_hours text,
 add column if not exists gstin text,
 add column if not exists msme_registration_number text,
 add column if not exists fssai_license_number text,
 add column if not exists gstin_verified boolean not null default false,
 add column if not exists msme_verified boolean not null default false,
 add column if not exists fssai_verified boolean not null default false;
revoke all on table public.business_identity_settings from anon, public;
grant select on table public.business_identity_settings to authenticated;
grant select (
 business_name,business_type,proprietor_name,website_url,support_hours,official_address,
 customer_care_email,customer_care_phone,grievance_officer_name,grievance_officer_designation,
 grievance_officer_email,grievance_officer_phone,gstin,msme_registration_number,
 fssai_license_number,gstin_verified,msme_verified,fssai_verified,updated_at
) on table public.business_identity_settings to anon;
grant insert, update on table public.business_identity_settings to authenticated;

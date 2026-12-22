# WORKLY FARM Supabase setup

This project uses the existing **WORKLY FARM** Supabase project. The database migration history confirms migrations **001–011** are applied. Do not create another project or re-run migrations on this database.

For a fresh development database only, apply these files in filename order:
- `supabase/migrations/202612220001_initial_marketplace.sql`
- `supabase/migrations/202612220002_security_and_cart.sql`
- `supabase/migrations/202612220003_data_api_grants.sql`
- `supabase/migrations/202612220004_admin_moderation.sql`
- `supabase/migrations/202612220005_cod_checkout.sql`
- `supabase/migrations/202612220006_product_image_storage.sql`
- `supabase/migrations/202612220007_seller_order_fulfilment.sql`
- `supabase/migrations/202612220008_delivery_partner_dispatch.sql`
- `supabase/migrations/202612220009_payments_delivery_proofs_returns.sql`
- `supabase/migrations/202612220010_delivery_proof_security_returns_admin.sql`
- `supabase/migrations/202612220011_admin_dashboard_online_checkout.sql`
- `supabase/migrations/202612220012_revoke_public_rls_helper.sql`

## Client configuration
Use the Project URL and publishable key. Never put the service-role key in Flutter, the browser, or a public GitHub file.

## Razorpay Edge Function
The `razorpay-payments` Edge Function is deployed. Configure these secrets in Supabase → Edge Functions → Secrets:
- `RAZORPAY_KEY_ID`
- `RAZORPAY_KEY_SECRET`
- `RAZORPAY_WEBHOOK_SECRET`

The function also uses Supabase's server-side `SUPABASE_SERVICE_ROLE_KEY` secret. Do not send any of these secret values in chat or commit them to GitHub.

Configure a Razorpay webhook to:
`https://bwbzcohfordgshszwggg.supabase.co/functions/v1/razorpay-payments/webhook`

Subscribe to `payment.captured` and `payment.failed`. The webhook validates the HMAC SHA-256 signature and verifies the order amount and INR currency before marking an order paid. Test this with Razorpay test mode first. Payment checkout UI and refund API execution are not yet complete, so do not enable live payment collection yet.

## Delivery GPS and proof
Migration 009 creates Realtime-enabled `delivery_location_updates`, private `delivery-proofs` storage, and proof metadata. Migration 010 requires proof metadata before a delivery partner can mark a job delivered. GPS updates are foreground-only while the partner page remains active; background tracking is not enabled.

## Returns and refunds
Customers can create return requests only for delivered orders. Admins can review requests with `admin_review_return_request`. Refund records are private and read-only to clients; actual gateway refund calls must run server-side after the provider account and refund policy are configured.

## Web Admin Dashboard
Deploy `admin-web/` as a separate Vercel project with Root Directory `admin-web`. Set:
- `NEXT_PUBLIC_SUPABASE_URL`
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`

Sign in with an account whose `profiles.role` is `admin`. The dashboard relies on Supabase RLS and never needs a service-role key in the browser.

## Admin account
Promote a trusted administrator manually from Supabase SQL Editor using the correct Auth UID:
```sql
update public.profiles set role='admin' where id='YOUR_AUTH_USER_UUID';
```

## Production checklist
- Complete Razorpay checkout UI, test-mode transactions, webhook replay/idempotency tests and refunds.
- Validate GPS permission, foreground lifecycle, reconnect and stale-location handling on physical Android devices.
- Test proof image/signature upload and access controls with customer, partner and admin accounts.
- Deploy the Vercel dashboard and verify role-gated access.
- Test order placement, inventory contention, cancellation, returns and refunds end-to-end.
- Configure backups, monitoring, rate limits and operational support before production use.

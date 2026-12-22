# WORKLY FARM Supabase setup

The existing **WORKLY FARM** Supabase project is already connected for this app. The eight marketplace migrations below have been applied to that project and verified in its migration history. Do not create a second project or re-run these migrations on the same database.

For a fresh development database only, open **SQL Editor** and run these migration files in filename order:
   - `supabase/migrations/202612220001_initial_marketplace.sql`
   - `supabase/migrations/202612220002_security_and_cart.sql`
   - `supabase/migrations/202612220003_data_api_grants.sql`
   - `supabase/migrations/202612220004_admin_moderation.sql`
   - `supabase/migrations/202612220005_cod_checkout.sql`
   - `supabase/migrations/202612220006_product_image_storage.sql`
   - `supabase/migrations/202612220007_seller_order_fulfilment.sql`
   - `supabase/migrations/202612220008_delivery_partner_dispatch.sql`
3. Copy the Project URL and the **publishable key** from the Supabase Connect panel.
4. Run the app with:

```sh
flutter pub get
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

Use only the publishable key in the Android client. Never put the `service_role` or secret key in the app, GitHub source, or a public build.

## Current live features

- Email/password registration and sign-in through Supabase Auth.
- Authenticated user profile row is created by a database trigger.
- Public catalogue reads only products with `status = active`.
- Signed-in customers can add products to their own cart.
- Orders page reads only the signed-in customer's orders through RLS.

The app falls back to a sample catalogue when Supabase credentials are not provided. COD checkout, seller approval, product photo upload and seller fulfilment are included in the current code. Online payment, standalone admin web dashboard, online payment, returns/refunds and end-to-end production tests are not included. Delivery partner onboarding, admin dispatch assignment and status-based customer tracking are included; live GPS tracking and proof-photo capture are not included. Do not use this build for live commercial orders until all migrations are applied and the complete flow is tested in your own Supabase project.


## Seller and admin setup

Apply `202612220004_admin_moderation.sql` after migrations 001–003. This enables admin-only seller approval and product moderation through Row Level Security. To designate a trusted administrator, first create/sign in to that user's account, then run this SQL in the Supabase SQL Editor using that user's Auth UID:

```sql
update public.profiles
set role = 'admin'
where id = 'YOUR_AUTH_USER_UUID';
```

Do not expose a service-role key in the app. The admin role must only be assigned by a trusted project owner in the SQL Editor. Sellers apply from Account → Sell on Workly Farm. Admins can review pending seller applications and product listings from Account → Admin moderation.


## Cash-on-delivery checkout

Apply `202612220005_cod_checkout.sql` after migrations 001–004. Then apply migration 006 to create the `product-images` Storage bucket and seller-only upload policies, and migration 007 to enable seller-specific order fulfilment. It creates the `place_order_from_cart(jsonb)` database function. The customer app collects a delivery address and calls this function to create an order, snapshot item prices, decrement inventory and clear the cart atomically. Only COD is enabled; online payment must not be represented as active until a payment provider and server-side webhook verification are configured.


## Delivery partner and dispatch

Apply `202612220008_delivery_partner_dispatch.sql` after migration 007. Customers can apply from Account → Join as Delivery Partner. An admin reviews applications from Account → Dispatch management. Only approved partners can receive an assignment. Admin assignment is restricted to orders for which every seller has marked their fulfilment as shipped (or delivered).

Partners update each assigned delivery through Assigned → Picked up → Out for delivery → Delivered. A failed attempt can be recorded from the first two active stages. Customers see the assigned partner and current delivery status in Orders. The database RPCs validate the signed-in admin/partner identity and enforce the state transitions.

This is status-based tracking, not live GPS. The current app does not collect background location, show a moving map marker, capture a delivery photo/signature, or integrate SMS/push notifications. Do not promise real-time location or proof-of-delivery features yet.

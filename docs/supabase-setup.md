# Supabase setup

1. Create a Supabase project on the Free plan.
2. Open **SQL Editor** and run these migration files in filename order:
   - `supabase/migrations/202612220001_initial_marketplace.sql`
   - `supabase/migrations/202612220002_security_and_cart.sql`
   - `supabase/migrations/202612220003_data_api_grants.sql`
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

The app falls back to a sample catalogue when Supabase credentials are not provided. Checkout, payment collection, seller approval UI, admin dashboard and delivery assignment are not yet implemented. Do not use this starter for real orders until those flows and database policies have been completed and tested.

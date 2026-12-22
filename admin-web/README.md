# WORKLY FARM Admin Dashboard

Standalone Next.js admin dashboard for the existing WORKLY FARM Supabase project.

## Deploy on Vercel
1. Import this repository into Vercel and set Root Directory to `admin-web`.
2. Add `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` from the existing WORKLY FARM Supabase project.
3. Deploy and sign in with a user whose `profiles.role` is `admin`.

Uses the signed-in admin session and Supabase Row Level Security. Never add a service-role key to this dashboard. Includes seller/product moderation and views for orders, returns, dispatch and payment records. Provider refund execution and reconciliation require configured server-side gateway credentials.

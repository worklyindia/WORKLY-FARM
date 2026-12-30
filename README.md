# Workly Mart

India-focused agricultural marketplace by Workly India. Independently implemented; Revos is used as a visual/feature reference only. No third-party proprietary source or assets are copied.

## Current modules
- Revos-inspired Flutter marketplace storefront (custom implementation): promotional hero, category discovery, search, product grid, product details, wishlist, and cart/account/order navigation.
- Product reviews with server-enforced purchase checks and customer-owned favourites (migration 013).
- Existing Supabase-backed customer storefront, categories, search, Supabase Auth, cart, COD checkout and order history retained.
- Seller onboarding, product listings, product image upload and seller-wise order fulfilment.
- In-app admin moderation and delivery dispatch.
- Delivery partner onboarding, dispatch queue, foreground GPS updates, and photo + recipient signature proof.
- Customer order screen subscribes to live delivery coordinates and can open the point in Google Maps.
- Standalone Next.js admin dashboard source in `admin-web/` for sellers, products, orders, returns, dispatch and payment records.
- Supabase schema for Razorpay payment intents, webhook transaction records, returns/refunds, live GPS and proof-of-delivery.

## Stack
- Flutter / Dart Android app
- Existing WORKLY FARM Supabase project: PostgreSQL, Auth, RLS, Storage, Realtime, Edge Functions
- Next.js admin dashboard (Vercel)
- GitHub Actions for Flutter analysis, tests and APK artifacts

## Setup
See [Supabase setup](docs/supabase-setup.md). The existing WORKLY FARM project has migrations 001–013 applied. Do not replay them on that database.
Run the Flutter app with the project's URL and publishable key using `--dart-define`. Never expose a service-role key in a client app or browser.

## Admin dashboard
Deploy `admin-web/` to Vercel with its root directory set to `admin-web`. Configure `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`. Sign in with an account whose profile role is `admin`.

## Payment gateway status
The Razorpay Edge Function `razorpay-payments` is deployed. Before live payments can be enabled, set `RAZORPAY_KEY_ID`, `RAZORPAY_KEY_SECRET`, and `RAZORPAY_WEBHOOK_SECRET` as Supabase Edge Function secrets, then configure the Razorpay webhook URL documented in the setup guide. The customer-side Razorpay checkout UI is integrated, but it still requires Razorpay test credentials and a verified end-to-end sandbox run. Admin refund initiation is implemented; provider webhook confirmation updates refund status. Never mark an order paid from the Android success callback; only the verified server webhook may do so.

## Delivery and returns limitations
GPS updates are sent while the delivery app page is active; Android background tracking is not yet implemented. Proof capture stores a camera photo and recipient signature in a private Storage bucket. Returns can be requested through the database workflow and reviewed by admins; the customer-facing returns screen and automated provider refunds still need completion.

## Production readiness
Not yet production-ready. Complete payment UI + sandbox/live gateway verification, refund provider calls, background location decision, notification delivery, monitoring, backup/recovery checks, and end-to-end tests on physical devices before accepting real orders.


## Customer Wallet And Refund Workflow

Customers can view wallet balances and transaction history, add a bank account, and request withdrawals. Withdrawal requests are reviewed by an admin; the admin records a UTR after completing the bank transfer. Approved order cancellations and eligible return refunds are credited to the customer's wallet. Seller wallets remain separate.

## Mobile navigation and admin moderation
- The bottom navigation always displays all four labels: Home, Categories, Orders, and More. The selected destination remains highlighted; the other labels stay visible.
- Admin Moderation retains its horizontal tab bar directly below the page header: All, Applications, Approved, Rejected, Removed, Products, Categories, Auth Users, Refunds, Razorpay Events, and Shiprocket Events.
- Shared Cost Settings remains a separate admin destination and is not merged into the moderation tabs.

## Verified GitHub Actions build
- Workflow: **Flutter checks and Android APK**
- Run: [#1020](https://github.com/worklyindia/Workly-Mart/actions/runs/52817590960)
- Commit tested: `c59ed7be3fca3648e74889176eefaf5712f20c9c` (README update)
- Result: **completed successfully**. Flutter checks and Android APK workflow passed for that commit.
- Subsequent UI navigation-label update: `ef09e5bbb839148de4a3597157c88592f77a80f6`. This later commit still requires its own CI run; the #1020 success does not verify this later change.

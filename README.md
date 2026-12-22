# Workly Farm

India-focused agricultural marketplace by Workly India.

> This is an independently implemented project. It does not copy source code, assets, or proprietary UI from third-party repositories.

## Planned applications
- **Customer (Flutter / Android):** browse crops and farm products, search, cart, checkout, orders, wishlist, profile.
- **Seller (Flutter / Android):** seller onboarding, KYC review status, product and inventory management, order fulfilment, payouts overview.
- **Admin (web):** seller approvals, product moderation, category management, order oversight, marketplace metrics.
- **Delivery (later phase):** assigned deliveries, pickup/drop status, proof of delivery.

## Stack
- Flutter + Dart for Android applications
- Supabase Free: PostgreSQL, Auth, Row Level Security, Storage
- GitHub Actions for Flutter checks

No paid service is required for the initial development setup. Payment gateway, SMS/WhatsApp and production delivery integrations will need provider configuration before launch.

## Repository status
The repository starts with a runnable Flutter customer-app shell and an initial Supabase schema. Seller workflows, admin dashboard, storage policies, checkout and production integrations are planned follow-up work; they are not represented as complete yet.

## Run
1. Install Flutter stable.
2. Run `flutter pub get`.
3. Run `flutter run`.

The starter currently uses local sample catalogue data. Supabase credentials are intentionally not committed.

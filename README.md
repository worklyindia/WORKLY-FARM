# Workly Farm

India-focused agricultural marketplace by Workly India.

This is an independently implemented project. It does not copy source code, assets, or proprietary UI from third-party repositories.

## Apps and modules

- **Customer Android app (Flutter):** catalogue, categories, search, account sign-in, cart starter and order history starter.
- **Seller app:** planned next — onboarding, KYC status, products, inventory and order fulfilment.
- **Admin web dashboard:** planned — seller approval, product moderation, categories and order oversight.
- **Delivery module:** planned — assigned deliveries and proof of delivery.

## Stack

- Flutter + Dart
- Supabase Free: PostgreSQL, Auth, Row Level Security and Storage
- GitHub Actions: analysis, tests and Android APK build

## Supabase setup

Follow [docs/supabase-setup.md](docs/supabase-setup.md). Credentials are passed at build/run time and are not committed.

## Run locally

```sh
flutter pub get
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

Without credentials the app opens in demo mode with sample products.

## Build status

Every push to `main` runs Flutter analysis, widget tests and a release APK build. The APK is uploaded as a GitHub Actions artifact for 14 days.

## Not production-complete yet

Checkout, payment gateway, seller approval screens, admin dashboard, storage upload policies, delivery operations and end-to-end order tests remain unfinished. The initial migrations are a development foundation and must be applied to your own Supabase project before live data works.

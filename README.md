# Workly Farm

India-focused agricultural marketplace by Workly India.

This is an independently implemented project. It does not copy source code, assets, or proprietary UI from third-party repositories.

## Apps and modules

- **Customer Android app (Flutter):** catalogue, categories, search, account sign-in, cart starter and order history starter.
- **Seller centre (in customer app):** seller application, admin approval status, product photo upload, product listing and per-seller order fulfilment (confirm → pack → ship → delivered).
- **Admin moderation (in customer app for admin accounts):** approve/reject seller applications and publish/reject products. A standalone web dashboard remains planned.
- **Delivery module:** not implemented yet — driver onboarding, dispatch assignment, live tracking and proof of delivery remain planned.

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

Online payment gateway (COD only), seller KYC, product video upload, standalone admin web dashboard, delivery-partner app/dispatch/live tracking, refunds/returns, notifications, production monitoring and end-to-end order tests remain unfinished. Apply every migration in filename order before using live features. The app has not yet passed a full end-to-end test against a configured Supabase project.

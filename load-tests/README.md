# Workly Mart load testing

## Safety
- Run only against an isolated Supabase **staging** project.
- The script refuses to start unless `TARGET_ENV=staging`.
- It sends read-only GET requests to public product and category browse endpoints.
- It does not create orders, charge payments, alter stock, send refunds, or call courier APIs.
- Never point this test at the live production project.

## Install
Install k6 from https://grafana.com/docs/k6/latest/set-up/install-k6/

## Run
Set the staging project's URL and publishable/anon key in your shell, then run:

```sh
TARGET_ENV=staging \
BASE_URL="https://YOUR-STAGING-PROJECT.supabase.co" \
SUPABASE_ANON_KEY="YOUR_STAGING_PUBLISHABLE_OR_ANON_KEY" \
k6 run load-tests/k6-public-browse.js
```

## Included profile
- Product browse ramps from 5 to 20, 50 and 100 requests/second.
- Category browse runs at 5 requests/second.
- Default pass thresholds: under 1% request failures, p95 below 500 ms, p99 below 1,000 ms.

These are an initial smoke/stress profile, **not proof of 1 crore sellers or 10 crore customers**. Before raising the load, seed staging with representative catalog/order data and monitor database CPU, memory, disk I/O, connection-pool saturation, lock waits, API latency, Storage/CDN egress, and Edge Function errors. Run authenticated checkout/wallet/payment tests separately with synthetic users and provider test mode only. Increase traffic in controlled stages and stop if error rate or latency breaches the agreed thresholds.

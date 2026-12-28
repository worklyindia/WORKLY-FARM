# WORKLY FARM — Shiprocket setup

The `shiprocket-api` Edge Function uses the Shiprocket Forward Shipment API. Once credentials and package dimensions are configured, creating a shipment for an order groups order items by seller, registers seller pickup details where needed, creates separate parcels, and stores AWB/tracking details.

## Supabase Edge Function Secrets

Set these under Supabase Dashboard → Project Settings → Edge Functions → Secrets:

- `SHIPROCKET_API_EMAIL` — Shiprocket API user email.
- `SHIPROCKET_API_PASSWORD` — that API user's password.
- `SHIPROCKET_WEBHOOK_TOKEN` — long random secret sent as the webhook's `x-api-key` header.

## Seller pickup settings

Each seller must save a pickup contact name, 10-digit mobile, email, complete street address, city, state, and 6-digit PIN code.

## Tracking webhook

Configure the Shiprocket tracking webhook URL:

`https://bwbzcohfordgshszwggg.supabase.co/functions/v1/carrier-tracking-hook`

Set its security token to the same value as `SHIPROCKET_WEBHOOK_TOKEN` in the `x-api-key` header.

## Automatic NDR evidence sync

When an authenticated tracking webhook reports an undelivered/NDR event, the webhook requests the shipment's NDR details from Shiprocket's `GET /v1/external/ndr/{AWB}` API and stores the exact reason and raw carrier response on the matching shipment. The Admin Trust & Protection Review screen displays the reason, latest buyer-response field, and any proof reference returned by the carrier.

**Important safeguards:**
- An NDR, RTO, generic undelivered status, or carrier remark does not automatically create a trust penalty.
- Customer-fault events still require Admin verification and an evidence reference. Carrier reasons can be inaccurate or disputed; courier failures and fake-attempt reports must not penalize customers.
- The NDR sync is best-effort. If the carrier API has not published NDR data yet, credentials are unavailable, or the API is temporarily unavailable, no penalty is created; the next tracking webhook can retry the sync.
- No production penalty event is auto-created by this integration.

## Seller Wallet settlement

A seller parcel becomes eligible for wallet settlement only after the shipment is marked delivered. The ledger records sale credit and verified actual carrier charges separately. Estimated rates are never treated as final invoiced freight.

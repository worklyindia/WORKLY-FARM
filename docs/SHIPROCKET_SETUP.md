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

When an authenticated tracking webhook reports an undelivered/NDR event, the webhook stores the raw webhook evidence and normalizes available reason, buyer response, proof reference and scan remarks. The Admin Trust & Protection Review screen displays the carrier reason, automated triage category, buyer response, proof reference, evidence source and sync time. Shiprocket may not include every field on every webhook.

**Important safeguards:**
- An NDR, RTO, generic undelivered status, or carrier remark does not automatically create a trust penalty.
- Customer-fault events still require Admin verification and an evidence reference. Carrier reasons can be inaccurate or disputed; courier failures and fake-attempt reports must not penalize customers.
- Evidence quality depends on the fields Shiprocket includes in its tracking webhook. Missing reason, buyer response or proof remains explicitly unavailable; do not infer it.
- Automated triage labels are candidates only. They never create trust events or restrictions.

## Address validation

The `shiprocket-customer-services` Edge Function exposes the authenticated `validate_address` action. It validates Indian PIN-code format and checks live courier serviceability from each seller pickup PIN to the customer's delivery PIN using Shiprocket's Courier Serviceability API. A serviceable PIN route does not prove that a street address or house number exists; the customer must provide and confirm the full address.

## Reverse pickup

The same authenticated function exposes `create_reverse_pickup`. The customer must own the delivered order, select the seller and a Shiprocket-supported return reason, and have a complete pickup address. First call the action without `courier_company_id` to receive return courier quotes; then call again with the selected `courier_company_id` and the exact `confirmed_return_rate`. The function rechecks the quote and refuses to book if the amount changed. Only after explicit rate confirmation does it create the Shiprocket return order, assign the selected courier AWB, and request reverse pickup. The result is stored in `shiprocket_returns`; the unique order/seller key prevents duplicate records. AWB assignment can incur Shiprocket wallet charges. If AWB or pickup booking fails after the return order was created, the saved return stays visible for Admin recovery and must not be blindly re-created.
- No production penalty event is auto-created by this integration.

## Seller Wallet settlement

A seller parcel becomes eligible for wallet settlement only after the shipment is marked delivered. The ledger records sale credit and verified actual carrier charges separately. Estimated rates are never treated as final invoiced freight.

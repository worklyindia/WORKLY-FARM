# WORKLY FARM — Shiprocket setup

The `shiprocket-api` Edge Function uses the Shiprocket Forward Shipment API. Once credentials and package dimensions are configured, creating a shipment for an order:

1. Groups order items by seller.
2. Adds the seller pickup address to the Shiprocket account through `vendor_details` when the seller pickup is not yet verified.
3. Creates a separate shipment for each seller.
4. Requests AWB, pickup, label, and manifest through the Forward Shipment API.
5. Stores each seller shipment separately so customer tracking can show every parcel.

## Supabase Edge Function Secrets

Set these under Supabase Dashboard → Project Settings → Edge Functions → Secrets:

- `SHIPROCKET_API_EMAIL` — Shiprocket API user email (create an API user under Shiprocket Settings → API).
- `SHIPROCKET_API_PASSWORD` — that API user's password.
- `SHIPROCKET_WEBHOOK_TOKEN` — a long random secret used to authenticate Shiprocket webhook calls.
- `SHIPROCKET_PACKAGE_LENGTH_CM` — actual packed parcel length in cm.
- `SHIPROCKET_PACKAGE_BREADTH_CM` — actual packed parcel breadth in cm.
- `SHIPROCKET_PACKAGE_HEIGHT_CM` — actual packed parcel height in cm.
- `SHIPROCKET_PACKAGE_WEIGHT_KG` — actual packed parcel weight in kg.

All four package measurements are required and must be greater than 0.5. Do not use placeholder dimensions or weight for real orders. The current product schema does not store per-product parcel dimensions/weight, so these settings represent the package profile used for each seller parcel until per-product packaging data is added.

## Seller pickup settings

Each seller must save:
- Pickup contact name and 10-digit mobile number.
- Pickup email address.
- Complete pickup street/address, city, state, and 6-digit PIN code.

The first shipment for a seller registers the pickup location with Shiprocket. Shiprocket may reject an address or require account-side verification; in that case the function returns the provider error and the admin must resolve it in Shiprocket before retrying.

## Shiprocket webhook

Configure the Shiprocket tracking webhook to call:

`https://bwbzcohfordgshszwggg.supabase.co/functions/v1/shiprocket-webhook`

Configure the webhook's API key/header as `x-api-key` with the same value as `SHIPROCKET_WEBHOOK_TOKEN`.

## Operational note

Shiprocket schedules pickup, but the seller still has to pack the parcel and hand it to the courier. Do not mark a seller parcel ready until it is physically packed. Run one low-value test order and verify AWB, pickup scheduling, manifest, tracking updates, and final delivery before accepting live customer orders.


## Seller Wallet settlement

Each seller has a separate INR wallet and a read-only transaction history in the Seller Dashboard.

- A seller parcel is eligible for settlement only after Shiprocket reports it as delivered.
- The ledger records the seller's order-item sale amount as a **credit** and the actual Shiprocket parcel delivery charge as a separate **debit**.
- A unique reference per shipment and transaction type prevents duplicate webhook deliveries from crediting/debiting twice.
- The delivery webhook first checks its payload/create response, then attempts Shiprocket's `GET /shipments/{shipment_id}` detail endpoint for an actual freight-charge field. If no recognized actual charge is returned, the parcel remains `pending_charge`; no estimated amount is deducted.
- History timestamps display in IST as `DD MMM YYYY | hh : mm AM/PM`.
- COD settlement/remittance timing from Shiprocket is separate from the delivered event; this wallet records the seller's delivered sale and courier charge, not a bank payout.

Do not manually invent a courier charge. Use the final actual parcel charge shown in Shiprocket billing/transaction records before completing any pending-charge settlement.

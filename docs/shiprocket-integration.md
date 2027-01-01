# Shiprocket integration (WORKLY FARM)

The Shiprocket adapter uses Supabase Edge Functions. Provider credentials stay server-side.

## Secrets to add later

In Supabase Dashboard → Edge Functions → Secrets, add:

- SHIPROCKET_API_EMAIL: API user email created under Shiprocket Settings → API.
- SHIPROCKET_API_PASSWORD: API user's generated password.
- SHIPROCKET_PICKUP_LOCATION: exact pickup-location name already saved in Shiprocket.
- SHIPROCKET_WEBHOOK_TOKEN: long random secret also entered as the Shiprocket webhook security token.
- Optional: SHIPROCKET_PACKAGE_LENGTH_CM, SHIPROCKET_PACKAGE_BREADTH_CM, SHIPROCKET_PACKAGE_HEIGHT_CM, SHIPROCKET_PACKAGE_WEIGHT_KG.

Never put these values in Flutter, the browser, GitHub, or chat. Package defaults must be confirmed against actual packed weight and dimensions before live shipments.

## Admin API

Invoke shiprocket-api with a signed-in admin session:

- { "action": "create_shipment", "order_id": "<WORKLY order UUID>" }
- { "action": "refresh_tracking", "order_id": "<WORKLY order UUID>" }
- { "action": "request_pickup", "order_id": "<WORKLY order UUID>" }

The function prevents duplicate creation when a Shiprocket shipment ID is already saved. If Shiprocket creates an order but AWB assignment fails, inspect the Shiprocket panel before retrying.

## Webhook

Configure this callback in Shiprocket Settings → API → Webhooks:

https://bwbzcohfordgshszwggg.supabase.co/functions/v1/shiprocket-webhook

Enable it and set its security token to the same value as SHIPROCKET_WEBHOOK_TOKEN. Shiprocket sends the token in x-api-key. The endpoint stores tracking events and updates the current shipment status.

## Before live use

- Verify the exact pickup address in Shiprocket.
- Verify recipient address, phone, city, state and PIN code.
- Enter accurate package weight/dimensions; defaults are placeholders.
- Check courier serviceability and freight before requesting pickup.
- Test with a test order first.
- Admin shipment controls and customer tracking timeline UI still need to be connected before end-to-end completion.

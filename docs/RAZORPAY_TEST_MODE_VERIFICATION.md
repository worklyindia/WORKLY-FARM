# Razorpay Test Mode Safety Verification

This procedure is for the dedicated Workly Mart TEST Supabase project and Razorpay Test Mode only. Do not use production Supabase credentials or Razorpay Live keys.

## 1. Test-project configuration

Set these Edge Function secrets on the TEST Supabase project:

- `RAZORPAY_KEY_ID`: Razorpay Test Mode key ID (must start with `rzp_test_`).
- `RAZORPAY_KEY_SECRET`: matching Razorpay Test Mode key secret.
- `RAZORPAY_WEBHOOK_SECRET`: the webhook secret configured for the Razorpay Test Mode webhook.

The payment functions reject missing or Live-mode key IDs. Keep the webhook secret separate from the API key secret.

## 2. Apply the database changes

Apply all pending repository migrations to the TEST Supabase project in timestamp order. The payment hardening migrations added in this change are:

- `20261231235992_razorpay_payment_idempotency_and_webhook_dedupe.sql`
- `20261231235993_razorpay_nightly_reconciliation.sql`
- `20261231235994_razorpay_single_shot_provider_order.sql`
- `20261231235995_razorpay_attempt_receipts.sql`
- `20261231235996_razorpay_late_payment_event_safety.sql`

Do not run these against the production project as part of this test. The migration stack also assumes the earlier marketplace/payment migrations have already been applied.

## 3. Deploy functions to TEST only

Deploy these Edge Functions to the TEST Supabase project:

- `razorpay-payments`
- `razorpay-reconciliation`

Do not deploy them to the production project during this verification.

## 4. Configure Razorpay Test Mode webhook

In the Razorpay Test Mode dashboard, configure the webhook URL:

`https://<TEST_PROJECT_REF>.supabase.co/functions/v1/razorpay-payments/webhook`

Use the same Test Mode webhook secret stored as `RAZORPAY_WEBHOOK_SECRET`. Subscribe to:

- `payment.authorized`
- `payment.failed`
- `payment.captured`
- `refund.processed`
- `refund.failed`

The endpoint verifies the HMAC signature against the raw request body and deduplicates by `x-razorpay-event-id`.

## 5. Run the request replay tests

Use a fresh, unpaid test order and a single UUID for that Workly order. Supply a test customer's access token. Never paste credentials into source files or commit them.

Example environment variables for the k6 scripts:

- `WORKLY_TEST_PROJECT=true`
- `SUPABASE_URL=<TEST_SUPABASE_URL>`
- `SUPABASE_PUBLISHABLE_KEY=<TEST_PUBLISHABLE_KEY>`
- `ACCESS_TOKEN=<TEST_CUSTOMER_ACCESS_TOKEN>`
- `WORKLY_ORDER_ID=<UNPAID_TEST_ORDER_UUID>`
- `PAYMENT_IDEMPOTENCY_KEY=<UUID_STORED_FOR_THIS_ORDER>`

Run these scripts from a k6 environment:

- `load-tests/razorpay-ten-taps.js`: 10 concurrent repeated create-order requests; all must return the same Razorpay order ID.
- `load-tests/razorpay-same-key-50.js`: 50 concurrent direct API calls with the same Workly key; all must return the same Razorpay order ID.
- `load-tests/razorpay-lost-response-retry.js`: deliberately times out the first HTTP response, then retries with the same key and checks that the provider order ID remains the same.

Each script is a test harness, not evidence that a live payment was charged or captured. Use a fresh test order for each run.

## 6. Verify duplicate webhook delivery

Use a captured Razorpay TEST payment and its exact webhook request body, signature, and event ID from the Razorpay Test Mode webhook log. Set:

- `WEBHOOK_URL=<TEST_WEBHOOK_URL>`
- `WEBHOOK_RAW_BODY=<EXACT_RAW_TEST_WEBHOOK_BODY>`
- `WEBHOOK_SIGNATURE=<RAZORPAY_TEST_WEBHOOK_SIGNATURE>`
- `RAZORPAY_EVENT_ID=<SAME_EVENT_ID>`
- `WORKLY_ORDER_ID=<MATCHING_WORKLY_TEST_ORDER_UUID>`
- `SUPABASE_SERVICE_ROLE_KEY=<TEST_PROJECT_SERVICE_ROLE_KEY>`

Run `load-tests/razorpay-webhook-replay.js`. It sends the same signed event three times and then checks that one durable webhook event row exists and the Workly order is paid. Use only the exact signed test event; changing the raw body invalidates its signature.

## 7. Verify lost response after payment capture

This final check requires a real Razorpay Test Mode checkout, not just a create-order API test:

1. Start checkout on a fresh test order.
2. Complete a successful Razorpay Test Mode payment.
3. Immediately close the app or disable the device network before the success callback can reach Workly Mart.
4. Reopen the app and open My Orders. Do not tap Pay again while the order says Checking.
5. Confirm the signed webhook or server-side status fetch changes the order to Paid.
6. Confirm the payment transaction has one captured provider payment ID for the attempt.

Repeat with the app closed immediately after the test payment. No Live Mode card or real-money payment is involved.

## 8. Nightly reconciliation

Add these GitHub Actions repository secrets, all pointing to the TEST Supabase project:

- `WORKLY_TEST_SUPABASE_URL`
- `WORKLY_TEST_SUPABASE_PUBLISHABLE_KEY`
- `WORKLY_TEST_SUPABASE_SERVICE_ROLE_KEY`

The scheduled workflow is `.github/workflows/razorpay-test-reconciliation.yml`. It runs on the default branch after the change is merged and can also be started manually from GitHub Actions. The TEST project must have the reconciliation migration, function, and Test Mode Razorpay secrets configured.

Open the Workly Mart admin dashboard connected to the TEST project and select **Razorpay Reconciliation** to review reports. Reports are read-only alerts. They do not issue refunds or alter payment records automatically.

## Important provider limitation

Razorpay documents the Orders API `receipt` as unique and idempotent: repeating the same receipt is rejected as a duplicate and the existing order should be fetched. A confirmed failed payment attempt requires a new Razorpay Order with a new receipt; Workly Mart keeps the same purchase UUID and derives the next unique attempt receipt. Razorpay webhooks are at-least-once and can arrive out of order, so the application records each event once and checks the complete payment list before allowing a retry.

A late authorization/capture can still arrive after an earlier attempt appeared failed. The app blocks further payment once a capture is recorded and marks late captures for admin reconciliation, but no payment integration can promise zero gateway-side late authorizations under every bank/network failure. Do not treat a timeout as a failed payment.

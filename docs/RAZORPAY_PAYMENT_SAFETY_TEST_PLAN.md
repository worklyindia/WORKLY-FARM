# Workly Mart — Razorpay payment safety (Test Mode only)

## Safety design

- The Android app creates one UUID for a Workly order, stores it in SharedPreferences before calling the server, and reuses it for every retry of that same order.
- The database stores that UUID, the amount in paise calculated from the saved Workly order, the provider order ID and the saved response. A unique index prevents the same key being assigned to two Workly orders.
- The Edge Function refuses a different key for the same order and refuses any amount change after the key is claimed.
- Razorpay Orders API receives a stable unique `receipt` derived from the UUID (`wm_` plus 32 hex characters). Razorpay documents receipt uniqueness and duplicate-receipt rejection as its idempotency behaviour. On timeout or duplicate response, Workly fetches the order by receipt and reuses it.
- The amount is calculated only from `orders.total_amount` (or the saved subtotal plus delivery fee fallback). No amount is accepted from the app.
- The Edge Function rejects Razorpay keys that do not start with `rzp_test_`. Do not configure live credentials in this test deployment.
- Captured payment verification and webhook events use the same atomic database RPC. Webhook event IDs are stored under a unique primary key; a repeated event is acknowledged without applying the payment transition again.
- `authorized` or ambiguous payments stay in `checking`. The app displays a do-not-pay-again state and checks Razorpay before offering a retry. A retry reuses the same Workly key and Razorpay order.
- Nightly reconciliation is read-only. It records mismatches for admin review and never changes payment state or issues refunds.

## Test-project setup (manual)

1. Use only the dedicated test Supabase project.
2. Run migrations in order:
   - `20261231235992_razorpay_payment_idempotency_and_webhook_dedupe.sql`
   - `20261231235993_razorpay_nightly_reconciliation.sql`
3. Deploy Edge Functions:
   - `razorpay-payments`
   - `razorpay-reconciliation`
4. Set Edge Function secrets to the Razorpay **Test Mode** Key ID (`rzp_test_...`), its matching Test Mode Key Secret, and the Test Mode webhook secret. Never use Live Mode credentials for this branch/test project.
5. In Razorpay Dashboard, switch to Test Mode and configure webhook URL:
   `https://YOUR-TEST-PROJECT.supabase.co/functions/v1/razorpay-payments/webhook`
   Subscribe to `payment.authorized`, `payment.failed`, and `payment.captured`. Set the webhook secret to the same Test Mode webhook secret stored in Supabase.
6. Build/install the updated Android app against the test Supabase project.

## Automated tests

### Ten taps / repeated API calls

Prepare a test customer with one pending Workly order. Generate one UUID and run:

```sh
WORKLY_TEST_PROJECT=true \
SUPABASE_URL="https://YOUR-TEST-PROJECT.supabase.co" \
SUPABASE_PUBLISHABLE_KEY="YOUR_TEST_PUBLISHABLE_KEY" \
ACCESS_TOKEN="TEST_CUSTOMER_ACCESS_TOKEN" \
WORKLY_ORDER_ID="YOUR_PENDING_TEST_ORDER_UUID" \
PAYMENT_IDEMPOTENCY_KEY="YOUR_UUID_FOR_THIS_ORDER" \
k6 run load-tests/razorpay-ten-taps.js
```

The script makes one initial request and ten concurrent retries. Every retry must return the same Razorpay order ID. The Flutter test `test/single_flight_action_test.dart` also exercises 50 rapid local taps against the shared single-flight guard.

### Three deliveries of one captured webhook

Complete one actual Razorpay Test Mode payment first. In Razorpay Dashboard → Developers → Webhooks, copy the exact raw JSON body, signature and event ID from the successful `payment.captured` delivery. Run:

```sh
WORKLY_TEST_PROJECT=true \
WEBHOOK_URL="https://YOUR-TEST-PROJECT.supabase.co/functions/v1/razorpay-payments/webhook" \
WEBHOOK_RAW_BODY='PASTE_EXACT_RAW_JSON' \
WEBHOOK_SIGNATURE="TEST_MODE_X_RAZORPAY_SIGNATURE" \
RAZORPAY_EVENT_ID="THE_ORIGINAL_X_RAZORPAY_EVENT_ID" \
k6 run load-tests/razorpay-webhook-replay.js
```

The same event ID is delivered three times. Expected: all deliveries receive 2xx; one event row is committed and the order remains completed once. Never fabricate a captured-payment webhook for a real customer or use a production webhook secret.

## Manual failure-injection tests

1. **Lost response after charge:** use a Razorpay Test Mode payment. Immediately disable network after the payment succeeds so the app cannot finish verification. Restore network and open Cart / pending payment. The app must query Razorpay and show paid; do not tap Checkout to create a new order.
2. **App closes after payment:** complete a Test Mode payment and force-close the app immediately. Confirm the signed `payment.captured` webhook marks the Workly order paid even while the app is closed.
3. **Authorized but not captured:** simulate an authorized payment in Test Mode if your account/payment method supports it. The app must show checking and must not offer another payment until Razorpay status is known.
4. **Amount tampering:** change the amount in a client request. The API ignores any client amount and uses the database amount. Reusing the same key after changing the Workly order total must be rejected.
5. **New purchase:** create a genuinely new Workly order. It must get a new UUID and a different Razorpay receipt.

## Nightly reconciliation

The workflow `.github/workflows/razorpay-test-reconciliation.yml` runs at 01:30 UTC after it is merged to the default branch. It compares recent local payment transactions with Razorpay Test Mode Orders and expanded payment lists. It records:
- Provider orders without a local payment transaction.
- Local payment transactions missing from the provider order list.
- Amount/currency mismatches.
- Captured provider payments not reflected as captured/paid locally.
- Local captured/paid states that disagree with the provider.
- Multiple captured payments reported against one provider order.

The admin dashboard has a **Razorpay Reconciliation** tab for reports and evidence. No mismatch is automatically refunded or rewritten.

Add these GitHub repository Actions secrets for the **test project only**:
- `SUPABASE_URL`
- `SUPABASE_PUBLISHABLE_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`

The reconciliation Edge Function independently checks that its Razorpay key is Test Mode. The workflow will not succeed until the function is deployed and these secrets are configured.

## Provider contract

Razorpay's current Orders API docs say `receipt` must be unique, and a repeated receipt returns a duplicate-request error; fetch the order by receipt and reuse it. Razorpay's Webhooks docs say delivery is at-least-once, duplicates are expected, the event ID header is unique, and events may arrive out of order. The provider's one-successful-payment-per-order rule is the final provider-side protection for one Workly payment order. These controls reduce duplicate charging risk; no integration can promise that payment providers, banks or networks will never have an outage or delayed status.

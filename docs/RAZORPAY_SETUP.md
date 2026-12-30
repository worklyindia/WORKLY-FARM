# Razorpay Payment Setup

## Supabase Edge Function

The payment API is deployed as:

`https://bwbzcohfordgshszwggg.supabase.co/functions/v1/razorpay-payments`

Routes:
- `POST /create-order` — authenticated customer creates or reuses a pending Razorpay order for their own unpaid Workly Mart order.
- `POST /webhook` — public Razorpay webhook endpoint; raw request body is verified with `RAZORPAY_WEBHOOK_SECRET`.
- `POST /create-refund` — authenticated admin-only refund request for an approved/received return.

## Automatic Payment Without A Workly Order

The checkout creates the Workly order first, then creates a Razorpay order with both `receipt` and `notes.workly_order_id` set to the Workly UUID. On a valid `payment.captured` webhook, the function checks the local payment transaction and order.

- If the local payment transaction is missing and the Workly order UUID is confirmed absent, the function records the captured payment in `razorpay_orphan_payment_refunds` and initiates a full Razorpay refund to the original payment method.
- The refund request uses a stable idempotency key based on the ledger row. Re-delivered payment webhooks therefore do not intentionally create a second refund.
- `refund.processed` and `refund.failed` update the orphan refund ledger.
- If the Workly order exists but its payment transaction mapping is missing, the function does **not** refund it. It returns a reconciliation-needed result so a valid order is not accidentally refunded.
- If the payment webhook has no valid Workly order UUID in Razorpay `notes.workly_order_id` or `receipt`, it is left unmatched for investigation rather than guessing which customer to refund.

The customer checkout must continue setting `receipt` and `notes.workly_order_id` to the Workly order UUID. Do not remove these fields.

## Supabase Edge Function Secrets

Set these in Supabase Dashboard → Edge Functions → Secrets. Never commit their values or send them in chat.

- `RAZORPAY_KEY_ID`
- `RAZORPAY_KEY_SECRET`
- `RAZORPAY_WEBHOOK_SECRET`

Use Razorpay Test Mode keys for end-to-end testing first. Switch to Live Mode only after successful test payments and webhook verification.

## Razorpay Dashboard Webhook

Webhook URL:

`https://bwbzcohfordgshszwggg.supabase.co/functions/v1/razorpay-payments/webhook`

Configure the same webhook secret as `RAZORPAY_WEBHOOK_SECRET` and subscribe to:
- `payment.captured`
- `payment.failed`
- `refund.processed`
- `refund.failed`

## Payment Safety

- The server calculates the amount from the customer's order; client-submitted amounts are not trusted.
- Only the authenticated order owner can create a payment order.
- Order payment status is changed to paid only by a valid, amount-matched Razorpay webhook.
- Refund webhooks are handled before payment-entity lookup because refund events carry a refund entity, not a payment entity.
- Repeated checkout requests reuse an existing `created` Razorpay order where available.
- Refund requests are admin-only and capped against the captured payment amount.

## Production Verification Checklist

1. Confirm all three secrets are configured without exposing their values.
2. Confirm Razorpay Dashboard webhook delivery returns HTTP 200 for test events.
3. Run a low-value Test Mode checkout and verify `payment_transactions.status = captured` and `orders.payment_status = paid`.
4. Run a test refund and verify `refund_transactions.status`, `return_requests.status`, and the payment transaction refund status.
5. In Test Mode, verify a deliberately unmatched captured payment with a valid Workly order UUID only in a controlled test environment; confirm the orphan ledger gets one refund ID and the refund webhook moves it to `processed` or `failed`.
6. Confirm the existing-order / missing-transaction case is marked for reconciliation and does not trigger a refund.
7. Only then switch to Live Mode and complete a real low-value payment with explicit business approval.
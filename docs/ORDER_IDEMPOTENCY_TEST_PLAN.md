# Workly Mart order idempotency test plan

Run only against the dedicated test Supabase project. Never point these scripts at production.

## 1. Fifty rapid UI taps

CI runs `test/single_flight_action_test.dart`. It invokes the same single-flight guard used by the Checkout button 50 times while the first request is pending and asserts exactly one action starts. It also checks that a failed action releases the guard for retry.

## 2. Fifty API requests with one key

Prepare one test account with a valid cart, India delivery address, and unexpired delivery quote. Use a fresh UUID as `IDEMPOTENCY_KEY`. The script's first request creates the order and deliberately treats its response as lost; the remaining 49 requests retry with the same key and must all receive the same order ID.

Example (run from a machine with k6 installed):

```sh
WORKLY_TEST_PROJECT=true \
SUPABASE_URL="https://YOUR-TEST-PROJECT.supabase.co" \
SUPABASE_PUBLISHABLE_KEY="YOUR_TEST_PUBLISHABLE_KEY" \
ACCESS_TOKEN="TEST_USER_ACCESS_TOKEN" \
IDEMPOTENCY_KEY="11111111-2222-4333-8444-555555555555" \
ORDER_REQUEST_JSON='{"delivery_address":{},"payment_method":"cod","delivery_quote":{}}' \
k6 run load-tests/order-idempotency.js
```

Replace the example JSON with the exact saved address and delivery quote returned for that test user's cart. Do not reuse the example UUID.

## 3. Two customers competing for the last unit

In the test project only:
1. Set one test product's available stock to exactly 1.
2. Put that product (quantity 1) in each of two different test customers' carts.
3. Generate a valid, separate delivery quote for each account.
4. Run `load-tests/order-last-stock-race.js` with both access tokens, two different UUID keys, and each account's own address/quote JSON.
5. Expected result: exactly one HTTP 200 order response and one HTTP 409 response containing the clear stock-changed message.

## 4. Lost connection and retry

The 50-request test intentionally discards the first successful response and retries the same key. Every retry must return the same saved order ID. The Android app also persists the pending key locally and calls the replay endpoint before starting another checkout.

## Not yet executed

The scripts require test-project credentials, a real test cart, and fresh delivery quotes. Those credentials are not in the repository or this chat, so no live API race test is claimed here. Do not add test secrets to GitHub source or logs.

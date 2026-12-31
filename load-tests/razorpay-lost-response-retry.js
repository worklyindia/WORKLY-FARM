import http from "k6/http";
import { check, fail, sleep } from "k6";

export const options = { vus: 1, iterations: 1 };

const base = __ENV.SUPABASE_URL;
const anon = __ENV.SUPABASE_PUBLISHABLE_KEY;
const token = __ENV.ACCESS_TOKEN;
const orderId = __ENV.WORKLY_ORDER_ID;
const key = __ENV.PAYMENT_IDEMPOTENCY_KEY;

function post(timeout = "30s") {
  return http.post(
    `${base}/functions/v1/razorpay-payments/create-order`,
    JSON.stringify({ order_id: orderId, idempotency_key: key }),
    { timeout, headers: {
      Authorization: `Bearer ${token}`,
      apikey: anon,
      "Content-Type": "application/json",
    }, tags: { test: "razorpay-lost-response-retry" } },
  );
}

export default function () {
  if (__ENV.WORKLY_TEST_PROJECT !== "true") fail("Test-project confirmation is required.");
  if (!base || !anon || !token || !orderId || !key) fail("Missing test Supabase URL/key, user token, order ID or payment UUID.");

  // Deliberately lose the first HTTP response. The server may still complete the
  // provider request. A retry must use the same purchase key and receipt.
  const first = post("1ms");
  sleep(3);
  const retry = post("30s");
  check(retry, {
    "retry recovers one provider order after lost response": (r) =>
      r.status === 200 && !!r.json("razorpay_order_id"),
  });
  const verify = post("30s");
  check(verify, {
    "subsequent retry returns the identical provider order": (r) =>
      r.status === 200 &&
      r.json("razorpay_order_id") === retry.json("razorpay_order_id"),
  });
  check(first, {
    "first request either completed or timed out as deliberately requested": (r) =>
      r.status === 200 || r.error !== undefined,
  });
}

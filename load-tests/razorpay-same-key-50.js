import http from "k6/http";
import { check, fail } from "k6";

export const options = {
  vus: 50,
  iterations: 50,
  thresholds: { checks: ["rate==1"] },
};

const base = __ENV.SUPABASE_URL;
const anon = __ENV.SUPABASE_PUBLISHABLE_KEY;
const token = __ENV.ACCESS_TOKEN;
const orderId = __ENV.WORKLY_ORDER_ID;
const key = __ENV.PAYMENT_IDEMPOTENCY_KEY;

function post() {
  return http.post(
    `${base}/functions/v1/razorpay-payments/create-order`,
    JSON.stringify({ order_id: orderId, idempotency_key: key }),
    { headers: {
      Authorization: `Bearer ${token}`,
      apikey: anon,
      "Content-Type": "application/json",
    }, tags: { test: "razorpay-same-key-50" } },
  );
}

export function setup() {
  if (__ENV.WORKLY_TEST_PROJECT !== "true") fail("Test-project confirmation is required.");
  if (!base || !anon || !token || !orderId || !key) fail("Missing test Supabase URL/key, user token, order ID or payment UUID.");
  if (!key.match(/^[0-9a-f-]{36}$/i)) fail("PAYMENT_IDEMPOTENCY_KEY must be a UUID.");
  const first = post();
  if (first.status !== 200 || !first.json("razorpay_order_id")) {
    fail(`Initial test payment intent not ready: HTTP ${first.status} ${first.body}`);
  }
  return { providerOrderId: first.json("razorpay_order_id") };
}

export default function (data) {
  const response = post();
  check(response, {
    "all 50 same-key calls return one provider order": (r) =>
      r.status === 200 && r.json("razorpay_order_id") === data.providerOrderId,
  });
}

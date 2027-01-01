import http from "k6/http";
import { check, fail } from "k6";

export const options = {
  vus: 49,
  iterations: 49,
  thresholds: {
    checks: ["rate==1"],
  },
};

const baseUrl = __ENV.SUPABASE_URL;
const publishableKey = __ENV.SUPABASE_PUBLISHABLE_KEY;
const accessToken = __ENV.ACCESS_TOKEN;
const idempotencyKey = __ENV.IDEMPOTENCY_KEY;
const request = JSON.parse(__ENV.ORDER_REQUEST_JSON || "{}");

function headers() {
  return {
    Authorization: `Bearer ${accessToken}`,
    apikey: publishableKey,
    "Content-Type": "application/json",
  };
}

function post(body) {
  return http.post(`${baseUrl}/functions/v1/place-order`, JSON.stringify(body), {
    headers: headers(),
    tags: { test: "same-key-order-idempotency" },
  });
}

export function setup() {
  if (__ENV.WORKLY_TEST_PROJECT !== "true") {
    fail("Refusing to run: set WORKLY_TEST_PROJECT=true only for the dedicated test Supabase project.");
  }
  if (!baseUrl || !publishableKey || !accessToken || !idempotencyKey ||
      !request.delivery_address || !request.delivery_quote || !request.payment_method) {
    fail("Missing test project URL, publishable key, user token, idempotency key, or order request JSON.");
  }

  const body = { ...request, idempotency_key: idempotencyKey };
  const first = post(body);
  if (first.status !== 200 || !first.json("order_id")) {
    fail(`Initial test order failed: HTTP ${first.status} ${first.body}`);
  }

  // The first response is intentionally treated as lost by the simulated client.
  return { body, expectedBody: first.json(), orderId: first.json("order_id") };
}

export default function (data) {
  const response = post(data.body);
  check(response, {
    "duplicate request returns HTTP 200": (r) => r.status === 200,
    "duplicate request returns the exact same order": (r) => r.json("order_id") === data.orderId,\n    "duplicate request returns the exact same response": (r) => JSON.stringify(r.json()) === JSON.stringify(data.expectedBody),
  });
}

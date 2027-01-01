import http from "k6/http";
import { Counter } from "k6/metrics";
import { check, fail } from "k6";

const created = new Counter("last_stock_orders_created");
const rejected = new Counter("last_stock_requests_rejected");

export const options = {
  vus: 2,
  iterations: 2,
  thresholds: {
    last_stock_orders_created: ["count==1"],
    last_stock_requests_rejected: ["count==1"],
  },
};

export function setup() {
  if (__ENV.WORKLY_TEST_PROJECT !== "true") {
    fail("Refusing to run: set WORKLY_TEST_PROJECT=true only for the dedicated test Supabase project.");
  }
  const required = ["SUPABASE_URL", "SUPABASE_PUBLISHABLE_KEY", "ACCESS_TOKEN_A",
    "ACCESS_TOKEN_B", "IDEMPOTENCY_KEY_A", "IDEMPOTENCY_KEY_B",
    "ORDER_REQUEST_JSON_A", "ORDER_REQUEST_JSON_B"];
  for (const key of required) if (!__ENV[key]) fail(`Missing ${key}`);
  if (__ENV.ACCESS_TOKEN_A === __ENV.ACCESS_TOKEN_B) {
    fail("The last-stock race requires two different test accounts.");
  }
  return {
    url: __ENV.SUPABASE_URL,
    apikey: __ENV.SUPABASE_PUBLISHABLE_KEY,
    tokens: [__ENV.ACCESS_TOKEN_A, __ENV.ACCESS_TOKEN_B],
    keys: [__ENV.IDEMPOTENCY_KEY_A, __ENV.IDEMPOTENCY_KEY_B],
    requests: [JSON.parse(__ENV.ORDER_REQUEST_JSON_A), JSON.parse(__ENV.ORDER_REQUEST_JSON_B)],
  };
}

export default function (data) {
  const index = __VU - 1;
  const body = { ...data.requests[index], idempotency_key: data.keys[index] };
  const response = http.post(`${data.url}/functions/v1/place-order`, JSON.stringify(body), {
    headers: {
      Authorization: `Bearer ${data.tokens[index]}`,
      apikey: data.apikey,
      "Content-Type": "application/json",
    },
    tags: { test: "last-stock-race" },
  });
  if (response.status === 200 && response.json("order_id")) created.add(1);
  else if (response.status === 409 && String(response.json("error") || "").includes("Product stock changed")) rejected.add(1);
  check(response, {
    "only success or explicit stock conflict": (r) =>
      (r.status === 200 && !!r.json("order_id")) ||
      (r.status === 409 && String(r.json("error") || "").includes("Product stock changed")),
  });
}

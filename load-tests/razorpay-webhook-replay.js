import http from "k6/http";
import { check, fail, sleep } from "k6";

export const options = {
  vus: 3,
  iterations: 3,
  thresholds: { checks: ["rate==1"] },
};

const url = __ENV.WEBHOOK_URL;
const raw = __ENV.WEBHOOK_RAW_BODY;
const signature = __ENV.WEBHOOK_SIGNATURE;
const eventId = __ENV.RAZORPAY_EVENT_ID;
const supabaseUrl = __ENV.SUPABASE_URL;
const serviceKey = __ENV.SUPABASE_SERVICE_ROLE_KEY;
const orderId = __ENV.WORKLY_ORDER_ID;

export function setup() {
  if (__ENV.WORKLY_TEST_PROJECT !== "true") fail("Test-project confirmation is required.");
  if (!url || !raw || !signature || !eventId || !supabaseUrl || !serviceKey || !orderId) {
    fail("Provide the exact test webhook URL/body/signature/event ID and test Supabase credentials/order ID.");
  }
}

export default function () {
  const response = http.post(url, raw, {
    headers: {
      "Content-Type": "application/json",
      "X-Razorpay-Signature": signature,
      "X-Razorpay-Event-Id": eventId,
    },
    tags: { test: "razorpay-webhook-replay" },
  });
  check(response, {
    "webhook delivery acknowledged": (r) => r.status >= 200 && r.status < 300,
  });
  sleep(1);
}

export function teardown() {
  const headers = {
    apikey: serviceKey,
    Authorization: `Bearer ${serviceKey}`,
  };
  const eventResponse = http.get(
    `${supabaseUrl}/rest/v1/razorpay_payment_webhook_events?event_id=eq.${encodeURIComponent(eventId)}&select=event_id`,
    { headers },
  );
  const orderResponse = http.get(
    `${supabaseUrl}/rest/v1/orders?id=eq.${encodeURIComponent(orderId)}&select=payment_status`,
    { headers },
  );
  const events = eventResponse.json();
  const orders = orderResponse.json();
  check(eventResponse, {
    "one durable webhook event row exists": (r) => r.status === 200 && Array.isArray(events) && events.length === 1,
  });
  check(orderResponse, {
    "Workly order is paid exactly once": (r) => r.status === 200 && Array.isArray(orders) && orders.length === 1 && orders[0].payment_status === "paid",
  });
}

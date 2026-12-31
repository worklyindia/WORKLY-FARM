import http from "k6/http";
import { check, fail } from "k6";

export const options = {
  vus: 3,
  iterations: 3,
  thresholds: { checks: ["rate==1"] },
};

const url = __ENV.WEBHOOK_URL;
const raw = __ENV.WEBHOOK_RAW_BODY;
const signature = __ENV.WEBHOOK_SIGNATURE;
const eventId = __ENV.RAZORPAY_EVENT_ID;

export function setup() {
  if (__ENV.WORKLY_TEST_PROJECT !== "true") fail("Test-project confirmation is required.");
  if (!url || !raw || !signature || !eventId) fail("Provide the exact raw test webhook body, test signature and event ID from Razorpay logs.");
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
}

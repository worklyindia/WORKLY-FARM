import {
  isTestModeKeyId,
  matchesRazorpayOrder,
  razorpayReceiptFromKey,
} from "../_shared/razorpay-idempotency.ts";

function assert(condition: unknown, message: string): asserts condition {
  if (!condition) throw new Error(message);
}

Deno.test("one UUID always maps to one unique Razorpay receipt", () => {
  const key = "9f6c9a21-7f4b-4e5c-9b77-4a4f91c7b53d";
  const first = razorpayReceiptFromKey(key);
  const retry = razorpayReceiptFromKey(key);
  assert(first === retry, "retry must reuse the receipt");
  assert(first === "wm_9f6c9a217f4b4e5c9b774a4f91c7b53d", "first attempt receipt should be stable");\n  assert(razorpayReceiptFromKey(key, 2) === "wm_9f6c9a217f4b4e5c9b774a4f91c7b53d_2", "retry after confirmed failure gets a new provider attempt receipt");
  assert(first.length <= 40, "receipt must fit Razorpay's limit");
});

Deno.test("different purchases get different provider receipts", () => {
  const first = razorpayReceiptFromKey("9f6c9a21-7f4b-4e5c-9b77-4a4f91c7b53d");
  const second = razorpayReceiptFromKey("9f6c9a21-7f4b-4e5c-9b77-4a4f91c7b53e");
  assert(first !== second, "new purchase must use a new receipt");
  assert(razorpayReceiptFromKey("9f6c9a21-7f4b-4e5c-9b77-4a4f91c7b53d", 2) !== first, "new provider attempt must use a different receipt");\n  assert(razorpayReceiptFromKey("9f6c9a21-7f4b-4e5c-9b77-4a4f91c7b53d", 2) !== first, "new provider attempt must use a different receipt");
});

Deno.test("provider order matching refuses a different amount or currency", () => {
  const order = {id:"order_test",receipt:"wm_abc",amount:15900,currency:"INR"};
  assert(matchesRazorpayOrder(order,"wm_abc",15900), "matching provider order should pass");
  assert(!matchesRazorpayOrder(order,"wm_abc",15901), "different amount must fail");
  assert(!matchesRazorpayOrder({...order,currency:"USD"},"wm_abc",15900), "different currency must fail");
  assert(!matchesRazorpayOrder({...order,receipt:"other"},"wm_abc",15900), "different receipt must fail");
});

Deno.test("live Razorpay keys are rejected by test-only mode guard", () => {
  assert(isTestModeKeyId("rzp_test_abc"), "test key should pass");
  assert(!isTestModeKeyId("rzp_live_abc"), "live key must fail");
  assert(!isTestModeKeyId(undefined), "missing key must fail");
});

import { mayCreateRazorpayOrder } from "../_shared/razorpay-idempotency.ts";

Deno.test("only the database's first create claim may POST a provider order", () => {
  assert(mayCreateRazorpayOrder({create_allowed:true}), "first claimed invocation should be allowed");
  assert(!mayCreateRazorpayOrder({create_allowed:false}), "retry must never POST another provider order");
  assert(!mayCreateRazorpayOrder({}), "missing claim must not POST");
  assert(!mayCreateRazorpayOrder(null), "missing claim must not POST");
  assert(!mayCreateRazorpayOrder({create_allowed:1}), "truthy non-boolean must not POST");
});

import { isUuid } from "./request-idempotency.ts";

export function razorpayReceiptFromKey(key: unknown, attemptNumber = 1): string {
  if (!isUuid(key)) throw new Error("A valid UUID payment key is required");
  if (!Number.isInteger(attemptNumber) || attemptNumber < 1 || attemptNumber > 99) {
    throw new Error("Payment attempt must be between 1 and 99");
  }
  const base = "wm_" + key.replaceAll("-", "").toLowerCase();
  return attemptNumber === 1 ? base : base + "_" + attemptNumber;
}

export function isTestModeKeyId(keyId: unknown): keyId is string {
  return typeof keyId === "string" && keyId.startsWith("rzp_test_");
}

export function matchesRazorpayOrder(
  order: Record<string, unknown>,
  receipt: string,
  amountPaise: number,
  allowLegacyReceipt = false,
): boolean {
  return typeof order.id === "string" &&
    (order.receipt === receipt || (allowLegacyReceipt && typeof order.receipt === "string")) &&
    Number(order.amount) === amountPaise &&
    order.currency === "INR";
}

export function mayCreateRazorpayOrder(claim: unknown): boolean {
  return !!claim && typeof claim === "object" &&
    (claim as Record<string, unknown>).create_allowed === true;
}

import { ipToSubjectId, isUuid } from "../_shared/request-idempotency.ts";

function assert(condition: unknown, message: string): asserts condition {
  if (!condition) throw new Error(message);
}

Deno.test("accepts only UUID idempotency keys", () => {
  assert(isUuid("9f6c9a21-7f4b-4e5c-9b77-4a4f91c7b53d"), "valid UUID should pass");
  assert(!isUuid("not-a-key"), "plain text should fail");
  assert(!isUuid(null), "null should fail");
});

Deno.test("IP subject is deterministic, valid UUID, and one-way", async () => {
  const first = await ipToSubjectId("203.0.113.10");
  const again = await ipToSubjectId("203.0.113.10");
  const other = await ipToSubjectId("203.0.113.11");
  assert(isUuid(first), "hash should be formatted as UUID");
  assert(first === again, "same IP should map to same subject");
  assert(first !== other, "different IPs should map to different subjects");
  assert(!first.includes("203.0.113.10"), "raw IP must not be stored as subject");
});

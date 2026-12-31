import { assert, assertEquals, assertNotEquals } from "jsr:@std/assert@1";
import { ipToSubjectId, isUuid } from "../_shared/request-idempotency.ts";

Deno.test("accepts only UUID idempotency keys", () => {
  assert(isUuid("9f6c9a21-7f4b-4e5c-9b77-4a4f91c7b53d"));
  assert(!isUuid("not-a-key"));
  assert(!isUuid(null));
});

Deno.test("IP subject is deterministic, valid UUID, and one-way", async () => {
  const first = await ipToSubjectId("203.0.113.10");
  const again = await ipToSubjectId("203.0.113.10");
  const other = await ipToSubjectId("203.0.113.11");
  assert(isUuid(first));
  assertEquals(first, again);
  assertNotEquals(first, other);
  assert(!first.includes("203.0.113.10"));
});

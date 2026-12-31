import { isAuthorizedAdmin } from "../_shared/admin-access.ts";

Deno.test("allows the configured owner only when the profile role is admin", () => {
  if (!isAuthorizedAdmin("gohilvishal7600@gmail.com", "admin", "gohilvishal7600@gmail.com")) {
    throw new Error("Expected the owner with admin role to be authorized");
  }
});

Deno.test("denies the configured owner when the profile role is missing or not admin", () => {
  for (const role of [null, undefined, "customer", "seller", ""]) {
    if (isAuthorizedAdmin("gohilvishal7600@gmail.com", role, "gohilvishal7600@gmail.com")) {
      throw new Error(`Unexpected authorization for profile role: ${role}`);
    }
  }
});

Deno.test("denies another account even when its profile role is admin", () => {
  if (isAuthorizedAdmin("other@example.com", "admin", "gohilvishal7600@gmail.com")) {
    throw new Error("Unexpected authorization for a different email");
  }
});

Deno.test("normalizes email casing and surrounding whitespace", () => {
  if (!isAuthorizedAdmin("  GOHILVISHAL7600@GMAIL.COM ", "admin", "gohilvishal7600@gmail.com")) {
    throw new Error("Expected normalized owner email to be authorized");
  }
});

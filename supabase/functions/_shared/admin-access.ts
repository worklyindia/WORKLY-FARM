export function isAuthorizedAdmin(
  userEmail: string | null | undefined,
  profileRole: string | null | undefined,
  ownerEmail: string,
): boolean {
  return (userEmail || "").trim().toLowerCase() === ownerEmail.toLowerCase()
    && profileRole === "admin";
}

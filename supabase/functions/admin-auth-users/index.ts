import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { isAuthorizedAdmin } from "../_shared/admin-access.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    const url = Deno.env.get("SUPABASE_URL");
    const anon = Deno.env.get("SUPABASE_ANON_KEY");
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !anon || !service) return json({ error: "Server configuration missing" }, 500);

    const authHeader = req.headers.get("Authorization");
    if (!authHeader) return json({ error: "Unauthorized" }, 401);

    const caller = createClient(url, anon, {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: authHeader } },
    });
    const { data: authData, error: authError } = await caller.auth.getUser();
    const user = authData.user;
    if (authError || !user) return json({ error: "Invalid session" }, 401);

    const admin = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: profile, error: profileError } = await admin.from("profiles").select("role").eq("id", user.id).maybeSingle();
    if (profileError) return json({ error: "Admin authorization could not be verified" }, 500);
    if (!isAuthorizedAdmin(user.email, profile?.role, "gohilvishal7600@gmail.com")) {
      return json({ error: "Admin access required" }, 403);
    }

    const body = await req.json().catch(() => ({}));
    if (body.action !== "list") return json({ error: "Unsupported action" }, 400);

    const users: Record<string, unknown>[] = [];
    for (let page = 1; page <= 100; page++) {
      const { data, error } = await admin.auth.admin.listUsers({ page, perPage: 1000 });
      if (error) throw error;
      const batch = data.users || [];
      users.push(...batch.map((u) => ({
        id: u.id,
        email: u.email || "",
        phone: u.phone || "",
        created_at: u.created_at,
        updated_at: u.updated_at,
        last_sign_in_at: u.last_sign_in_at || null,
        email_confirmed_at: u.email_confirmed_at || null,
        phone_confirmed_at: u.phone_confirmed_at || null,
        banned_until: u.banned_until || null,
        providers: (u.app_metadata?.providers || []) as string[],
        full_name: u.user_metadata?.full_name || u.user_metadata?.name || "",
      })));
      if (batch.length < 1000) break;
    }

    return json({ users, total: users.length });
  } catch (error) {
    console.error("admin-auth-users:", error);
    return json({ error: error instanceof Error ? error.message : "Request failed" }, 500);
  }
});

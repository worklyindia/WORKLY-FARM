import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { ImageMagick, initializeImageMagick, MagickFormat, MagickReadSettings } from "npm:@imagemagick/magick-wasm@0.0.30";
import { validateImage, MAX_UPLOAD_BYTES } from "./upload-validation.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-media-purpose",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Vary": "Origin",
};
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { ...cors, "Content-Type": "application/json; charset=utf-8", "X-Content-Type-Options": "nosniff", "Cache-Control": "no-store" },
});

let magickReady: Promise<void> | null = null;
async function initMagick() {
  if (!magickReady) {
    magickReady = (async () => {
      const wasm = await Deno.readFile(new URL("magick.wasm", import.meta.resolve("npm:@imagemagick/magick-wasm@0.0.30")));
      await initializeImageMagick(wasm);
    })();
  }
  await magickReady;
}

async function readLimited(req: Request): Promise<Uint8Array> {
  const declared = Number(req.headers.get("content-length") || "0");
  if (declared > MAX_UPLOAD_BYTES) throw new Error("File is too large. Maximum allowed size is 5 MB.");
  if (!req.body) throw new Error("Choose a photo to upload.");
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > MAX_UPLOAD_BYTES) {
        await reader.cancel();
        throw new Error("File is too large. Maximum allowed size is 5 MB.");
      }
      chunks.push(value);
    }
  } finally { reader.releaseLock(); }
  const bytes = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.byteLength; }
  return bytes;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const url = Deno.env.get("SUPABASE_URL");
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !service) return json({ error: "Upload service is not configured." }, 503);
    const admin = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });

    // Public product/category/seller images are served through this response so nosniff is guaranteed.
    if (req.method === "GET") {
      const path = new URL(req.url).searchParams.get("path") || "";
      const parts = path.split("/");
      if (parts.length !== 2 || !/^[0-9a-fA-F-]{36}$/.test(parts[0]) || !parts[1].endsWith(".jpg") || !/^[0-9a-fA-F-]{36}$/.test(parts[1].slice(0, -4))) return json({ error: "Invalid media path." }, 400);
      const { data: file, error } = await admin.storage.from("product-images").download(path);
      if (error || !file) return json({ error: "Photo not found." }, 404);
      return new Response(file, { status: 200, headers: {
        ...cors, "Content-Type": "image/jpeg", "X-Content-Type-Options": "nosniff",
        "Content-Security-Policy": "default-src 'none'; sandbox",
        "Content-Disposition": 'inline; filename="photo.jpg"', "Cache-Control": "public, max-age=3600, immutable",
      }});
    }
    if (req.method !== "POST") return json({ error: "Use POST to upload a photo." }, 405);
  try {
    const url = Deno.env.get("SUPABASE_URL");
    const anon = Deno.env.get("SUPABASE_ANON_KEY");
    if (!url || !anon) return json({ error: "Upload service is not configured." }, 503);
    const auth = req.headers.get("Authorization") || "";
    if (!auth.startsWith("Bearer ")) return json({ error: "Sign in before uploading a photo." }, 401);
    const userClient = createClient(url, anon, { global: { headers: { Authorization: auth } }, auth: { persistSession: false, autoRefreshToken: false } });
    const { data: userData, error: userError } = await userClient.auth.getUser();
    if (userError || !userData.user) return json({ error: "Your session has expired. Sign in again." }, 401);
    const user = userData.user;
    const purpose = req.headers.get("x-media-purpose") || "";
    const allowed = ["product-image", "seller-logo", "category-logo", "profile-avatar", "delivery-proof"];
    if (!allowed.includes(purpose)) return json({ error: "This upload type is not supported." }, 400);

    const { data: profile } = await admin.from("profiles").select("role").eq("id", user.id).maybeSingle();
    const isAdmin = profile?.role === "admin";
    if (purpose === "category-logo" && !isAdmin) return json({ error: "Only an authorised admin can upload category logos." }, 403);
    if (purpose === "product-image" || purpose === "seller-logo") {
      const { data: seller } = await admin.from("seller_profiles").select("verification_status").eq("user_id", user.id).maybeSingle();
      if (!isAdmin && seller?.verification_status !== "approved") return json({ error: "Only approved sellers can upload marketplace photos." }, 403);
    }
    const assignmentId = req.headers.get("x-assignment-id") || "";
    if (purpose === "delivery-proof") {
      if (!/^[0-9a-fA-F-]{36}$/.test(assignmentId)) return json({ error: "Delivery assignment is invalid." }, 400);
      const { data: partner } = await admin.from("delivery_partner_profiles").select("id,verification_status").eq("user_id", user.id).maybeSingle();
      if (!partner || partner.verification_status !== "approved") return json({ error: "Only the assigned approved delivery partner can upload proof." }, 403);
      const { data: assignment } = await admin.from("delivery_assignments").select("id").eq("id", assignmentId).eq("partner_id", partner.id).eq("status", "out_for_delivery").maybeSingle();
      if (!assignment) return json({ error: "This delivery is not assigned to your account or is not out for delivery." }, 403);
    }

    const { data: quota, error: quotaError } = await admin.rpc("consume_media_upload_quota", { p_user_id: user.id, p_daily_limit: 20 });
    if (quotaError) return json({ error: "Upload limit check is temporarily unavailable. Try again later." }, 503);
    if (quota !== true) return json({ error: "Daily photo upload limit reached (20 per day). Try again tomorrow." }, 429);

    const source = await readLimited(req);
    const detected = validateImage(source);
    await initMagick();
    const inputFormat = detected.format === "jpeg" ? MagickFormat.Jpeg : detected.format === "png" ? MagickFormat.Png : MagickFormat.WebP;
    const settings = new MagickReadSettings({ format: inputFormat });
    let output: Uint8Array | null = null;
    await ImageMagick.read(source, settings, async (image) => {
      if (image.width !== detected.width || image.height !== detected.height) throw new Error("Image dimensions could not be verified.");
      if (image.width > 2048 || image.height > 2048) {
        if (image.width >= image.height) image.resize(2048, 0);
        else image.resize(0, 2048);
      }
      image.quality = 86;
      await image.write(MagickFormat.Jpeg, (data) => { output = new Uint8Array(data); });
    });
    if (!(output instanceof Uint8Array) || output.length < 4 || output.length > 8 * 1024 * 1024 || output[0] !== 0xff || output[1] !== 0xd8) {
      return json({ error: "The photo could not be safely converted. Please choose another photo." }, 422);
    }

    const bucket = purpose === "profile-avatar" ? "profile-avatars" : purpose === "delivery-proof" ? "delivery-proofs" : "product-images";
    const path = purpose === "delivery-proof" ? assignmentId + "/" + crypto.randomUUID() + ".jpg" : user.id + "/" + crypto.randomUUID() + ".jpg";
    const { error: uploadError } = await admin.storage.from(bucket).upload(path, output, {
      contentType: "image/jpeg", cacheControl: "3600", upsert: false,
    });
    if (uploadError) return json({ error: "Photo could not be saved. Please try again." }, 502);

    if (purpose === "profile-avatar") {
      const { data: signed, error: signError } = await admin.storage.from(bucket).createSignedUrl(path, 3600);
      if (signError || !signed?.signedUrl) return json({ error: "Photo saved but its private link could not be created." }, 502);
      return json({ path, signedUrl: signed.signedUrl, expiresIn: 3600, contentType: "image/jpeg" }, 201);
    }
    if (purpose === "delivery-proof") {
      const { data: signed, error: signError } = await admin.storage.from(bucket).createSignedUrl(path, 3600);
      if (signError || !signed?.signedUrl) return json({ error: "Proof photo saved but its private link could not be created." }, 502);
      return json({ path, signedUrl: signed.signedUrl, expiresIn: 3600, contentType: "image/jpeg" }, 201);
    }
    const publicUrl = url + "/functions/v1/secure-media-upload?path=" + encodeURIComponent(path);
    return json({ path, url: publicUrl, contentType: "image/jpeg" }, 201);
  } catch (error) {
    const message = error instanceof Error ? error.message : "Photo upload failed. Please try again.";
    const safe = /too large|dimensions|unsupported|invalid image|empty|choose a real|svg/i.test(message) ? message : "Photo processing failed. Please choose a standard JPEG, PNG or WebP photo.";
    return json({ error: safe }, 400);
  }
});

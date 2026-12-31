# Workly Mart secure media uploads

## Accepted uploads
- JPEG, PNG and WebP raster images only. SVG, GIF, PDF, archives, video and arbitrary documents are rejected by the upload endpoint.
- Raw upload limit: 5 MiB. Header-level dimensions are checked before image decoding: <= 6000 x 6000 and <= 20 megapixels.
- Every accepted image is decoded with ImageMagick WASM and re-encoded to JPEG, max 2048 px on the long edge, quality 86. Re-encoding removes original EXIF/GPS and embedded comment/metadata payloads.
- Server-generated UUID filenames; original filenames are never used in object paths.
- Authenticated uploads only; 20 images/user/UTC day, enforced atomically in Postgres.
- Product images, seller logos and category logos are public JPEGs in the separate Supabase Storage domain. Customer avatars are private and the upload endpoint returns a one-hour signed URL.
- No SVG or client-supplied MIME is trusted. Responses include nosniff. Storage content type is always image/jpeg.

## Deploy
1. Apply `20261231235997_secure_media_uploads.sql` to the TEST Supabase project first.
2. Deploy `secure-media-upload` to TEST with JWT verification enabled. It uses the existing Supabase URL, anon key and service-role key environment variables. Never expose service-role key in app or website bundles.
3. Set function memory/time limits using the project plan's supported Edge Function settings; the code caps input bytes and decoded dimensions. Decoder performs no outbound network calls.
4. Replace all direct uploads with the secure endpoint before removing old direct-write policies. This migration deliberately removes direct writes; older app builds will fail uploads until updated.
5. Backfill old avatar URLs to private object paths only after migrating those objects and changing profile readers. Existing legacy avatar URLs may continue to render until then; new uploads store the private object path.
6. Reprocess or delete existing untrusted public objects separately. This migration does not certify old objects.
7. Product videos are not accepted by this hardened endpoint. Existing video files remain readable for legacy listings; new video upload should remain disabled until a dedicated transcode/scan pipeline exists.

## Tests
Run:
```sh
deno test supabase/functions/secure-media-upload/upload-validation_test.ts
deno check supabase/functions/secure-media-upload/index.ts
```
Also manually test the endpoint with a valid iPhone JPEG and Android JPEG/PNG, text renamed .jpg, EXIF/comment-bearing JPEG, >5 MiB input, a path-traversal filename (filename is not sent or used), and SVG with script. Confirm returned images are JPEG, dimensions <=2048 px, and EXIF/comment metadata absent.

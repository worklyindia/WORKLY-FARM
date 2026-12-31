import { assertEquals, assertThrows } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { detectImage, validateImage, isSafePublicImagePath } from "./upload-validation.ts";
import { ImageMagick, initializeImageMagick, MagickFormat } from "npm:@imagemagick/magick-wasm@0.0.30";

Deno.test("rejects text renamed to jpg", () => {
  assertEquals(detectImage(new TextEncoder().encode("not really a jpeg")), null);
  assertThrows(() => validateImage(new TextEncoder().encode("not really a jpeg")), Error, "Unsupported");
});

Deno.test("rejects SVG with script", () => {
  const svg = new TextEncoder().encode('<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>');
  assertEquals(detectImage(svg), null);
});

Deno.test("rejects files over 5 MB before decode", () => {
  assertThrows(() => validateImage(new Uint8Array(5 * 1024 * 1024 + 1)), Error, "too large");
});

Deno.test("rejects malformed JPEG signature without dimensions", () => {
  assertEquals(detectImage(new Uint8Array([0xff, 0xd8, 0xff, 0xd9])), null);
});

Deno.test("accepts a minimal valid PNG header and reads dimensions", () => {
  const png = new Uint8Array(24);
  png.set([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a],0);
  png.set([0x49,0x48,0x44,0x52],12);
  png.set([0,0,4,0],16); png.set([0,0,3,0],20);
  assertEquals(validateImage(png), {format:"png",width:1024,height:768});
});

Deno.test("rejects decompression-sized dimensions", () => {
  const png = new Uint8Array(24);
  png.set([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a],0);
  png.set([0x49,0x48,0x44,0x52],12);
  png.set([0,0x40,0,0],16); png.set([0,0x40,0,0],20);
  assertThrows(() => validateImage(png), Error, "dimensions are too large");
});

Deno.test("rejects traversal and arbitrary stored object names", () => {
  assertEquals(isSafePublicImagePath("../avatar.jpg"), false);
  assertEquals(isSafePublicImagePath("user/avatar.jpg"), false);
  assertEquals(isSafePublicImagePath("00000000-0000-0000-0000-000000000000/11111111-1111-1111-1111-111111111111.jpg"), true);
});

Deno.test("re-encoding removes a JPEG comment containing script text", async () => {
  const wasm = await Deno.readFile(new URL("magick.wasm", import.meta.resolve("npm:@imagemagick/magick-wasm@0.0.30")));
  await initializeImageMagick(wasm);
  const baseHolder: { value?: Uint8Array } = {};
  await ImageMagick.read("logo:", async (image) => {
    image.resize(16, 16);
    await image.write(MagickFormat.Jpeg, (data) => { baseHolder.value = new Uint8Array(data); });
  });
  const base = baseHolder.value;
  if (!base) throw new Error("Test JPEG could not be generated.");
  const comment = new TextEncoder().encode("<script>alert('safe-test')</script>");
  const length = comment.length + 2;
  const marker = new Uint8Array([0xff, 0xfe, (length >> 8) & 0xff, length & 0xff, ...comment]);
  const withComment = new Uint8Array(base.length + marker.length);
  withComment.set(base.slice(0, 2), 0);
  withComment.set(marker, 2);
  withComment.set(base.slice(2), 2 + marker.length);
  const cleanHolder: { value?: Uint8Array } = {};
  await ImageMagick.read(withComment, MagickFormat.Jpeg, async (image) => {
    image.autoOrient();
    image.strip();
    await image.write(MagickFormat.Jpeg, (data) => { cleanHolder.value = new Uint8Array(data); });
  });
  const clean = cleanHolder.value;
  if (!clean) throw new Error("Sanitized JPEG was not generated.");
  const text = new TextDecoder().decode(clean);
  assertEquals(text.includes("<script>alert('safe-test')</script>"), false);
});

import { assertEquals, assertThrows } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { detectImage, validateImage } from "./upload-validation.ts";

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

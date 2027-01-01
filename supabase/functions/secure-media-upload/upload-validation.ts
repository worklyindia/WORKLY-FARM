export const MAX_UPLOAD_BYTES = 5 * 1024 * 1024;
export const MAX_IMAGE_WIDTH = 6000;
export const MAX_IMAGE_HEIGHT = 6000;
export const MAX_IMAGE_PIXELS = 20_000_000;

export type DetectedImage = { format: "jpeg" | "png" | "webp"; width: number; height: number };

function u16be(b: Uint8Array, i: number) { return (b[i] << 8) | b[i + 1]; }
function u24le(b: Uint8Array, i: number) { return b[i] | (b[i + 1] << 8) | (b[i + 2] << 16); }
function u32be(b: Uint8Array, i: number) { return (b[i] * 0x1000000) + (b[i + 1] << 16) + (b[i + 2] << 8) + b[i + 3]; }

export function detectImage(bytes: Uint8Array): DetectedImage | null {
  if (bytes.length >= 24 &&
      bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47 &&
      bytes[4] === 0x0d && bytes[5] === 0x0a && bytes[6] === 0x1a && bytes[7] === 0x0a &&
      String.fromCharCode(...bytes.slice(12, 16)) === "IHDR") {
    return { format: "png", width: u32be(bytes, 16), height: u32be(bytes, 20) };
  }

  if (bytes.length >= 12 &&
      String.fromCharCode(...bytes.slice(0, 4)) === "RIFF" &&
      String.fromCharCode(...bytes.slice(8, 12)) === "WEBP") {
    const chunk = String.fromCharCode(...bytes.slice(12, 16));
    if (chunk === "VP8X" && bytes.length >= 30) {
      return { format: "webp", width: u24le(bytes, 24) + 1, height: u24le(bytes, 27) + 1 };
    }
    if (chunk === "VP8L" && bytes.length >= 25 && bytes[20] === 0x2f) {
      const b1 = bytes[21], b2 = bytes[22], b3 = bytes[23], b4 = bytes[24];
      return { format: "webp", width: 1 + (((b2 & 0x3f) << 8) | b1), height: 1 + (((b4 & 0x0f) << 10) | (b3 << 2) | ((b2 & 0xc0) >> 6)) };
    }
    if (chunk === "VP8 " && bytes.length >= 30 && bytes[23] === 0x9d && bytes[24] === 0x01 && bytes[25] === 0x2a) {
      return { format: "webp", width: (bytes[26] | (bytes[27] << 8)) & 0x3fff, height: (bytes[28] | (bytes[29] << 8)) & 0x3fff };
    }
    return null;
  }

  if (bytes.length >= 4 && bytes[0] === 0xff && bytes[1] === 0xd8) {
    let offset = 2;
    while (offset + 4 <= bytes.length) {
      if (bytes[offset] !== 0xff) { offset++; continue; }
      const marker = bytes[offset + 1];
      offset += 2;
      if (marker === 0xd8 || marker === 0xd9 || (marker >= 0xd0 && marker <= 0xd7)) continue;
      if (offset + 2 > bytes.length) return null;
      const length = u16be(bytes, offset);
      if (length < 2 || offset + length > bytes.length) return null;
      const isSof = [0xc0,0xc1,0xc2,0xc3,0xc5,0xc6,0xc7,0xc9,0xca,0xcb,0xcd,0xce,0xcf].includes(marker);
      if (isSof) {
        if (length < 7) return null;
        return { format: "jpeg", height: u16be(bytes, offset + 3), width: u16be(bytes, offset + 5) };
      }
      offset += length;
    }
  }
  return null;
}

export function validateImage(bytes: Uint8Array): DetectedImage {
  if (bytes.byteLength === 0) throw new Error("The selected file is empty.");
  if (bytes.byteLength > MAX_UPLOAD_BYTES) throw new Error("Image is too large. Maximum allowed size is 5 MB.");
  const image = detectImage(bytes);
  if (!image) throw new Error("Unsupported or invalid image. Choose a real JPEG, PNG or WebP photo. SVG and renamed files are not accepted.");
  if (!Number.isInteger(image.width) || !Number.isInteger(image.height) || image.width < 1 || image.height < 1) throw new Error("The image dimensions are invalid.");
  if (image.width > MAX_IMAGE_WIDTH || image.height > MAX_IMAGE_HEIGHT || image.width * image.height > MAX_IMAGE_PIXELS) {
    throw new Error("Image dimensions are too large. Maximum is 6000 × 6000 pixels and 20 megapixels.");
  }
  return image;
}

export function isSafePublicImagePath(path: string): boolean {
  const parts = path.split("/");
  const uuid = /^[0-9a-fA-F-]{36}$/;
  return parts.length === 2 && uuid.test(parts[0]) && parts[1].endsWith(".jpg") && uuid.test(parts[1].slice(0, -4));
}

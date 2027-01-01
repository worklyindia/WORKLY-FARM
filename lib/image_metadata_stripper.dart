import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// A metadata-free image payload and the matching Storage object metadata.
class SanitizedImageUpload {
  const SanitizedImageUpload({required this.bytes, required this.extension, required this.contentType});
  final Uint8List bytes;
  final String extension;
  final String contentType;
}

/// Re-encodes an untrusted image and removes embedded metadata before upload.
SanitizedImageUpload sanitizeImageForUpload(Uint8List source, {int quality = 82}) {
  if (quality < 1 || quality > 100) throw ArgumentError.value(quality, 'quality', 'Must be between 1 and 100');
  final decoded = img.decodeImage(source);
  if (decoded == null) throw const FormatException('Selected file is not a supported image');
  final sanitized = img.bakeOrientation(decoded);
  sanitized.exif = img.ExifData();
  sanitized.iccProfile = null;
  sanitized.textData = null;
  if (sanitized.hasAlpha) {
    return SanitizedImageUpload(bytes: Uint8List.fromList(img.encodePng(sanitized)), extension: 'png', contentType: 'image/png');
  }
  return SanitizedImageUpload(bytes: Uint8List.fromList(img.encodeJpg(sanitized, quality: quality)), extension: 'jpg', contentType: 'image/jpeg');
}

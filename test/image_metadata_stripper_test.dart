import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:workly_farm/image_metadata_stripper.dart';

void main() {
  test('removes EXIF metadata and keeps JPEG readable', () {
    final source = img.Image(width: 8, height: 8);
    source.setPixelRgba(2, 3, 220, 40, 30, 255);
    source.exif.imageIfd.make = 'Workly Test Camera';
    final result = sanitizeImageForUpload(img.encodeJpg(source, quality: 95));
    final cleaned = img.decodeImage(result.bytes);
    expect(result.extension, 'jpg');
    expect(result.contentType, 'image/jpeg');
    expect(cleaned, isNotNull);
    expect(cleaned!.width, 8);
    expect(cleaned.height, 8);
    expect(cleaned.exif.imageIfd.make, isNull);
    expect(cleaned.iccProfile, isNull);
    expect(cleaned.textData, isNull);
  });
  test('removes PNG text metadata and preserves transparency', () {
    final source = img.Image(width: 4, height: 4, numChannels: 4);
    source.setPixelRgba(0, 0, 220, 40, 30, 0);
    source.setPixelRgba(1, 1, 220, 40, 30, 255);
    source.textData = {'XML:com.adobe.xmp': '<x:xmpmeta>private location metadata</x:xmpmeta>'};
    final result = sanitizeImageForUpload(img.encodePng(source));
    final cleaned = img.decodeImage(result.bytes);
    expect(result.extension, 'png');
    expect(result.contentType, 'image/png');
    expect(cleaned, isNotNull);
    expect(cleaned!.hasAlpha, isTrue);
    expect(cleaned.getPixel(0, 0).a.toInt(), 0);
    expect(cleaned.textData, isNull);
    expect(cleaned.hasExif, isFalse);
    expect(cleaned.iccProfile, isNull);
  });
  test('rejects invalid image bytes', () {
    expect(() => sanitizeImageForUpload(Uint8List.fromList([1, 2, 3, 4])), throwsFormatException);
  });
  test('rejects invalid JPEG quality', () {
    final jpeg = img.encodeJpg(img.Image(width: 2, height: 2));
    expect(() => sanitizeImageForUpload(jpeg, quality: 0), throwsArgumentError);
  });
}
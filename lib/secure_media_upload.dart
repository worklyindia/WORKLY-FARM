import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SecureMediaUpload {
  static const int maxBytes = 5 * 1024 * 1024;
  static Future<Map<String, dynamic>> uploadXFile(XFile file, {required String purpose, String? assignmentId}) async {
    final size = await file.length();
    if (size <= 0) throw Exception('The selected file is empty.');
    if (size > maxBytes) throw Exception('Image is too large. Maximum allowed size is 5 MB.');
    return uploadBytes(await file.readAsBytes(), purpose: purpose, assignmentId: assignmentId);
  }
  static Future<Map<String, dynamic>> uploadBytes(Uint8List bytes, {required String purpose, String? assignmentId}) async {
    if (bytes.isEmpty) throw Exception('The selected file is empty.');
    if (bytes.length > maxBytes) throw Exception('Image is too large. Maximum allowed size is 5 MB.');
    final response = await Supabase.instance.client.functions.invoke('secure-media-upload',
      body: bytes, headers: {'x-media-purpose': purpose, 'Content-Type': 'application/octet-stream', if (assignmentId != null) 'x-assignment-id': assignmentId});
    if (response.status < 200 || response.status >= 300 || response.data is! Map) {
      final message = response.data is Map ? response.data['error'] : null;
      throw Exception(message?.toString() ?? 'Photo upload failed. Please try again.');
    }
    return Map<String, dynamic>.from(response.data as Map);
  }
  static Future<String?> signedAvatarUrl(String? value) async {
    if (value == null || value.isEmpty) return null;
    if (value.startsWith('http://') || value.startsWith('https://')) return value;
    return Supabase.instance.client.storage.from('profile-avatars').createSignedUrl(value, 3600);
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AppSecureStorage {
  AppSecureStorage([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _kGeminiApiKey = 'affiliateclip_gemini_api_key';

  Future<String?> readGeminiApiKey() => _storage.read(key: _kGeminiApiKey);

  Future<void> saveGeminiApiKey(String value) =>
      _storage.write(key: _kGeminiApiKey, value: value.trim());

  Future<void> deleteGeminiApiKey() => _storage.delete(key: _kGeminiApiKey);
}

final secureStorageProvider = Provider<AppSecureStorage>((ref) {
  return AppSecureStorage();
});

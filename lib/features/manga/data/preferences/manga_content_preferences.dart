import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class MangaContentPreferences {
  MangaContentPreferences({
    FlutterSecureStorage? storage,
  }) : _storage = storage ?? const FlutterSecureStorage();

  static const String _suggestiveKey =
      'anime_friends_manga_suggestive_enabled_v1';

  final FlutterSecureStorage _storage;

  Future<bool> isSuggestiveEnabled() async {
    try {
      final value = await _storage.read(key: _suggestiveKey);
      return value == 'true';
    } catch (_) {
      return false;
    }
  }

  Future<void> setSuggestiveEnabled(bool enabled) {
    return _storage.write(
      key: _suggestiveKey,
      value: enabled ? 'true' : 'false',
    );
  }
}

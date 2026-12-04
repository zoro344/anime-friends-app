import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class MangaExtensionPreferenceStore {
  Future<Map<String, bool>> load();

  Future<void> setEnabled(String id, bool enabled);
}

class MangaExtensionPreferences implements MangaExtensionPreferenceStore {
  MangaExtensionPreferences({
    FlutterSecureStorage? storage,
  }) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _key = 'anime_friends_manga_extensions_enabled_v1';

  static const extensionIds = <String>[
    'mangafire',
    'comix',
  ];

  @override
  Future<Map<String, bool>> load() async {
    final result = <String, bool>{};

    for (final id in extensionIds) {
      try {
        final value = await _storage.read(key: '$_key.$id');
        result[id] = value == null || value == 'true';
      } catch (_) {
        result[id] = true;
      }
    }

    return result;
  }

  @override
  Future<void> setEnabled(String id, bool enabled) async {
    if (!extensionIds.contains(id)) {
      throw ArgumentError.value(id, 'id', 'Unknown manga extension');
    }

    await _storage.write(
      key: '$_key.$id',
      value: enabled ? 'true' : 'false',
    );
  }
}

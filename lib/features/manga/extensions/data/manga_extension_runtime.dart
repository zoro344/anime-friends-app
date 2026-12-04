import '../../domain/manga_source.dart';
import '../../domain/manga_source_registry.dart';
import 'manga_extension_preferences.dart';
import 'adapters/manga_extension_transport.dart';

class MangaExtensionRuntime {
  MangaExtensionRuntime({
    required MangaSourceRegistry registry,
    MangaExtensionPreferenceStore? preferences,
  })  : _registry = registry,
        _preferences = preferences ?? MangaExtensionPreferences();

  final MangaSourceRegistry _registry;
  final MangaExtensionPreferenceStore _preferences;

  static const extensionIds = <String>{
    'mangafire',
    'comix',
  };

  final Map<String, MangaSource> _adapters = {};

  Map<String, bool> _enabled = {
    'mangafire': true,
    'comix': true,
  };

  Future<void>? _initialization;

  Map<String, bool> get enabledExtensions => Map.unmodifiable(_enabled);

  Set<String> get availableExtensions => {
        for (final id in extensionIds)
          if (_isAdapterRegistered(id)) id,
      };

  bool isEnabled(String id) => _enabled[id] ?? false;

  bool isAvailable(String id) => _isAdapterRegistered(id);

  bool isConfigured(String id) {
    final adapter = _adapters[id];
    return adapter != null &&
        (adapter is! MangaExtensionAdapterStatus || adapter.isConfigured);
  }

  bool _isAdapterRegistered(String id) {
    final adapter = _adapters[id];
    return adapter != null &&
        identical(_registry.getSource(id), adapter);
  }

  Future<void> initialize() async {
    final pending = _initialization;

    if (pending != null) {
      await pending;
      return;
    }

    final loading = _loadPreferences();
    _initialization = loading;

    try {
      await loading;
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Future<void> _loadPreferences() async {
    final loaded = await _preferences.load();

    _enabled = {
      for (final id in extensionIds) id: loaded[id] ?? true,
    };

    for (final entry in _adapters.entries) {
      if (_enabled[entry.key] == true) {
        _registerAdapterIfAvailable(entry.key, entry.value);
      }
    }
  }

  Future<void> registerAdapter(MangaSource adapter) async {
    await initialize();

    final id = adapter.id;

    if (!extensionIds.contains(id)) {
      throw ArgumentError.value(
        id,
        'adapter.id',
        'Unknown built-in manga extension',
      );
    }

    final existingAdapter = _adapters[id];

    if (existingAdapter != null && !identical(existingAdapter, adapter)) {
      throw StateError('An adapter is already registered for $id.');
    }

    if (isEnabled(id)) {
      _registerAdapterIfAvailable(id, adapter);
    }

    _adapters[id] = adapter;
  }

  void _registerAdapterIfAvailable(String id, MangaSource adapter) {
final existing = _registry.getSource(id);

    if (existing == null) {
      _registry.register(adapter);
      return;
    }

    if (!identical(existing, adapter)) {
      throw StateError(
        'A different manga source already uses extension ID: $id',
      );
    }
  }

  Future<void> setEnabled(String id, bool enabled) async {
    await initialize();

    if (!extensionIds.contains(id)) {
      throw ArgumentError.value(
        id,
        'id',
        'Unknown manga extension',
      );
    }

    final adapter = _adapters[id];
    final existing = _registry.getSource(id);

    if (enabled &&
        adapter != null &&
        existing != null &&
        !identical(existing, adapter)) {
      throw StateError(
        'A different manga source already uses extension ID: $id',
      );
    }

    await _preferences.setEnabled(id, enabled);

    _enabled = {
      ..._enabled,
      id: enabled,
    };

    if (adapter == null) return;

    if (enabled) {
      _registerAdapterIfAvailable(id, adapter);
    } else if (identical(_registry.getSource(id), adapter)) {
      _registry.unregister(id);
    }
  }
}

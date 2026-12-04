import 'package:flutter_test/flutter_test.dart';
import 'package:anime_friends/features/manga/domain/manga_source.dart';
import 'package:anime_friends/features/manga/domain/manga_source_registry.dart';
import 'package:anime_friends/features/manga/domain/models/manga_source_models.dart';
import 'package:anime_friends/features/manga/extensions/data/manga_extension_preferences.dart';
import 'package:anime_friends/features/manga/extensions/data/adapters/manga_extension_transport.dart';
import 'package:anime_friends/features/manga/extensions/data/manga_extension_runtime.dart';

class FakeExtensionPreferences implements MangaExtensionPreferenceStore {
  FakeExtensionPreferences({
    Map<String, bool>? initial,
  }) : values = {
          'mangafire': true,
          'comix': true,
          ...?initial,
        };

  final Map<String, bool> values;

  @override
  Future<Map<String, bool>> load() async => Map.of(values);

  @override
  Future<void> setEnabled(String id, bool enabled) async {
    values[id] = enabled;
  }
}

class FakeExtensionSource implements MangaSource {
  FakeExtensionSource(this.id);

  @override
  final String id;

  @override
  String get name => id;

  @override
  String get version => '1.0.0';

  @override
  Future<List<MangaSearchResult>> searchManga(String query) async => [];

  @override
  Future<List<MangaChapter>> getChapters(String mangaSourceId) async => [];

  @override
  Future<List<MangaPage>> getPages(MangaChapter chapter) async => [];
}

class FakeUnconfiguredExtensionSource extends FakeExtensionSource
    implements MangaExtensionAdapterStatus {
  FakeUnconfiguredExtensionSource(String id) : super(id);

  @override
  bool get isConfigured => false;
}

void main() {
  group('MangaExtensionRuntime', () {
    test('loads enabled state and reports unavailable adapters', () async {
      final preferences = FakeExtensionPreferences(
        initial: {'comix': false},
      );
      final runtime = MangaExtensionRuntime(
        registry: MangaSourceRegistry(),
        preferences: preferences,
      );

      await runtime.initialize();

      expect(runtime.isEnabled('mangafire'), isTrue);
      expect(runtime.isEnabled('comix'), isFalse);
      expect(runtime.availableExtensions, isEmpty);
      expect(runtime.isAvailable('mangafire'), isFalse);
    });

    test('registers an adapter only when its saved setting is enabled',
        () async {
      final registry = MangaSourceRegistry();
      final runtime = MangaExtensionRuntime(
        registry: registry,
        preferences: FakeExtensionPreferences(
          initial: {'comix': false},
        ),
      );
      final mangaFire = FakeExtensionSource('mangafire');
      final comix = FakeExtensionSource('comix');

      await runtime.initialize();
      await runtime.registerAdapter(mangaFire);
      await runtime.registerAdapter(comix);

      expect(registry.getSource('mangafire'), same(mangaFire));
      expect(registry.getSource('comix'), isNull);
      expect(runtime.availableExtensions, {'mangafire'});
    });

    test('registers a built-in adapter without a configured transport', () async {
      final registry = MangaSourceRegistry();
      final runtime = MangaExtensionRuntime(
        registry: registry,
        preferences: FakeExtensionPreferences(),
      );
      final adapter = FakeUnconfiguredExtensionSource('mangafire');

      await runtime.initialize();
      await runtime.registerAdapter(adapter);

      expect(runtime.isEnabled('mangafire'), isTrue);
      expect(runtime.isAvailable('mangafire'), isTrue);
      expect(runtime.isConfigured('mangafire'), isFalse);
      expect(runtime.availableExtensions, {'mangafire'});
      expect(registry.getSource('mangafire'), same(adapter));

      await runtime.setEnabled('mangafire', false);
      expect(runtime.isAvailable('mangafire'), isFalse);
      expect(registry.getSource('mangafire'), isNull);

      await runtime.setEnabled('mangafire', true);
      expect(runtime.isAvailable('mangafire'), isTrue);
      expect(runtime.isConfigured('mangafire'), isFalse);
      expect(registry.getSource('mangafire'), same(adapter));
    });

    test('disabling and re-enabling unregisters and restores the adapter',
        () async {
      final registry = MangaSourceRegistry();
      final runtime = MangaExtensionRuntime(
        registry: registry,
        preferences: FakeExtensionPreferences(),
      );
      final adapter = FakeExtensionSource('mangafire');

      await runtime.initialize();
      await runtime.registerAdapter(adapter);

      expect(registry.getSource('mangafire'), same(adapter));

      await runtime.setEnabled('mangafire', false);

      expect(runtime.isEnabled('mangafire'), isFalse);
      expect(registry.getSource('mangafire'), isNull);

      await runtime.setEnabled('mangafire', true);

      expect(runtime.isEnabled('mangafire'), isTrue);
      expect(registry.getSource('mangafire'), same(adapter));
    });

    test('does not remove MangaDex when an extension is disabled', () async {
      final registry = MangaSourceRegistry();
      final mangaDex = FakeExtensionSource('mangadex');
      registry.register(mangaDex);

      final runtime = MangaExtensionRuntime(
        registry: registry,
        preferences: FakeExtensionPreferences(),
      );

      await runtime.initialize();
      await runtime.setEnabled('mangafire', false);

      expect(registry.getSource('mangadex'), same(mangaDex));
    });

    test('rejects unknown adapter IDs', () async {
      final runtime = MangaExtensionRuntime(
        registry: MangaSourceRegistry(),
        preferences: FakeExtensionPreferences(),
      );

      await expectLater(
        runtime.registerAdapter(FakeExtensionSource('unknown')),
        throwsArgumentError,
      );
    });

    test('rejects a conflicting source already in the registry', () async {
      final registry = MangaSourceRegistry();
      final existing = FakeExtensionSource('mangafire');
      final adapter = FakeExtensionSource('mangafire');
      registry.register(existing);

      final runtime = MangaExtensionRuntime(
        registry: registry,
        preferences: FakeExtensionPreferences(),
      );

      await expectLater(
        runtime.registerAdapter(adapter),
        throwsStateError,
      );

      expect(registry.getSource('mangafire'), same(existing));

    registry.unregister('mangafire');
    await runtime.registerAdapter(adapter);

    expect(registry.getSource('mangafire'), same(adapter));
    });
  });
}

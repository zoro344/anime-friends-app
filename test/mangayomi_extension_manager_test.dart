import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:anime_friends/features/manga/extensions/data/mangayomi/mangayomi_extension_manager.dart';
import 'package:anime_friends/features/manga/extensions/data/mangayomi/mangayomi_repository_catalogue_service.dart';

const _repositoriesKey = 'anime_friends_mangayomi_repositories_v1';
const _installedKey = 'anime_friends_mangayomi_installed_sources_v1';
const _indexUrl = 'https://repo.example/manga/index.json';

Map<String, dynamic> _sourceManifest({
  String version = '1.0.0',
  String name = 'Test Manga Source',
}) {
  return {
    'id': 7,
    'name': name,
    'baseUrl': 'https://manga.example/',
    'sourceCodeUrl': 'sources/test.js',
    'version': version,
    'itemType': 0,
    'sourceCodeLanguage': 1,
    'lang': 'en',
  };
}

class _MemoryStorage implements FlutterSecureStorage {
  final Map<String, String> values = {};
  String? failWriteKey;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final key = invocation.namedArguments[const Symbol('key')] as String?;

    if (invocation.memberName == #read) {
      return Future<String?>.value(key == null ? null : values[key]);
    }

    if (invocation.memberName == #write) {
      final value =
          invocation.namedArguments[const Symbol('value')] as String?;

      if (key != null && key == failWriteKey) {
        return Future<void>.error(
          StateError('Simulated secure-storage write failure.'),
        );
      }

      if (key != null && value != null) {
        values[key] = value;
      }
      return Future<void>.value();
    }

    return super.noSuchMethod(invocation);
  }
}

http.Client _catalogueClient() {
  return MockClient((request) async {
    if (request.url.toString() == _indexUrl) {
      return http.Response(
        jsonEncode([_sourceManifest()]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    return http.Response('', 404);
  });
}

void main() {
  group('MangayomiExtensionManager', () {
    test('persists repositories and restores source metadata and URI context',
        () async {
      final storage = _MemoryStorage();
      final firstService = MangayomiRepositoryCatalogueService(
        client: _catalogueClient(),
        lookupHost: (_) async => [InternetAddress('93.184.216.34')],
      );
      final firstManager = MangayomiExtensionManager(
        catalogueService: firstService,
        storage: storage,
      );

      await firstManager.initialize();
      await firstManager.addRepository(_indexUrl);
      await firstManager.refreshRepository(_indexUrl);

      final source = firstManager.catalogueEntries.single;
      final originalKey = source.key;

      await firstManager.saveSourceMetadata(originalKey);
      await firstManager.setEnabled(originalKey, false);

      expect(firstManager.savedSources.single.enabled, isFalse);

      final secondService = MangayomiRepositoryCatalogueService(
        client: _catalogueClient(),
        lookupHost: (_) async => [InternetAddress('93.184.216.34')],
      );
      final secondManager = MangayomiExtensionManager(
        catalogueService: secondService,
        storage: storage,
      );

      await secondManager.initialize();

      expect(secondManager.repositories, hasLength(1));
      expect(
        secondManager.repositories.single.url.toString(),
        'https://repo.example/manga/',
      );

      expect(secondManager.savedSources, hasLength(1));
      final restored = secondManager.savedSources.single;

      expect(restored.enabled, isFalse);
      expect(restored.entry.key, originalKey);
      expect(
        restored.entry.repository.toString(),
        _indexUrl,
      );
      expect(
        restored.entry.sourceCodeUrl.toString(),
        'https://repo.example/manga/sources/test.js',
      );

      firstManager.dispose();
      secondManager.dispose();
      firstService.dispose();
      secondService.dispose();
    });

    test('failed initialization publishes no partial state and can retry',
        () async {
      final storage = _MemoryStorage()
        ..values[_repositoriesKey] = jsonEncode([_indexUrl])
        ..values[_installedKey] = '{invalid json';

      final service = MangayomiRepositoryCatalogueService(
        client: _catalogueClient(),
        lookupHost: (_) async => [InternetAddress('93.184.216.34')],
      );
      final manager = MangayomiExtensionManager(
        catalogueService: service,
        storage: storage,
      );

      await expectLater(
        manager.initialize(),
        throwsFormatException,
      );

      expect(manager.repositories, isEmpty);
      expect(manager.savedSources, isEmpty);

      storage.values[_installedKey] = '[]';

      await manager.initialize();

      expect(manager.repositories, hasLength(1));
      expect(manager.repositories.single.url.toString(),
          'https://repo.example/manga/');

      manager.dispose();
      service.dispose();
    });

    test('updates changed metadata without changing source version', () async {
      final storage = _MemoryStorage();
      var sourceName = 'Original Source';

      final service = MangayomiRepositoryCatalogueService(
        client: MockClient((request) async {
          if (request.url.toString() == _indexUrl) {
            return http.Response(
              jsonEncode([_sourceManifest(name: sourceName)]),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('', 404);
        }),
        lookupHost: (_) async => [InternetAddress('93.184.216.34')],
      );

      final manager = MangayomiExtensionManager(
        catalogueService: service,
        storage: storage,
      );

      await manager.initialize();
      await manager.addRepository(_indexUrl);
      await manager.refreshRepository(_indexUrl);

      final key = manager.catalogueEntries.single.key;
      await manager.saveSourceMetadata(key);
      await manager.setEnabled(key, false);

      final originalInstalledAt = manager.savedSources.single.installedAt;

      sourceName = 'Updated Source';
      await manager.refreshRepository(_indexUrl);
      await manager.saveSourceMetadata(key);

      final saved = manager.savedSources.single;
      expect(saved.entry.name, 'Updated Source');
      expect(saved.entry.version, '1.0.0');
      expect(saved.enabled, isFalse);
      expect(saved.installedAt, originalInstalledAt);

      manager.dispose();
      service.dispose();
    });

    test('rolls back manager state when secure-storage writes fail',
        () async {
      final storage = _MemoryStorage();
      final service = MangayomiRepositoryCatalogueService(
        client: _catalogueClient(),
        lookupHost: (_) async => [InternetAddress('93.184.216.34')],
      );
      final manager = MangayomiExtensionManager(
        catalogueService: service,
        storage: storage,
      );

      await manager.initialize();

      storage.failWriteKey = _repositoriesKey;
      await expectLater(
        manager.addRepository(_indexUrl),
        throwsStateError,
      );
      expect(manager.repositories, isEmpty);

      storage.failWriteKey = null;
      await manager.addRepository(_indexUrl);
      await manager.refreshRepository(_indexUrl);

      final key = manager.catalogueEntries.single.key;

      storage.failWriteKey = _installedKey;
      await expectLater(
        manager.saveSourceMetadata(key),
        throwsStateError,
      );
      expect(manager.savedSources, isEmpty);

      storage.failWriteKey = null;
      await manager.saveSourceMetadata(key);
      expect(manager.savedSources.single.enabled, isTrue);

      storage.failWriteKey = _installedKey;
      await expectLater(
        manager.setEnabled(key, false),
        throwsStateError,
      );
      expect(manager.savedSources.single.enabled, isTrue);

      storage.failWriteKey = _installedKey;
      await expectLater(
        manager.removeSourceMetadata(key),
        throwsStateError,
      );
      expect(manager.savedSources, hasLength(1));
      expect(manager.savedSources.single.enabled, isTrue);

      storage.failWriteKey = _repositoriesKey;
      await expectLater(
        manager.removeRepository(_indexUrl),
        throwsStateError,
      );
      expect(manager.repositories, hasLength(1));

      manager.dispose();
      service.dispose();
    });

    test('rejects adding the same repository twice', () async {
      final storage = _MemoryStorage();
      final service = MangayomiRepositoryCatalogueService(
        client: _catalogueClient(),
        lookupHost: (_) async => [InternetAddress('93.184.216.34')],
      );
      final manager = MangayomiExtensionManager(
        catalogueService: service,
        storage: storage,
      );

      await manager.initialize();
      await manager.addRepository(_indexUrl);

      await expectLater(
        manager.addRepository(_indexUrl),
        throwsStateError,
      );

      expect(manager.repositories, hasLength(1));

      manager.dispose();
      service.dispose();
    });

    test('rejects a repository hostname resolving to a private address',
        () async {
      var requestCount = 0;
      final service = MangayomiRepositoryCatalogueService(
        client: MockClient((request) async {
          requestCount++;
          return http.Response('[]', 200);
        }),
        lookupHost: (_) async => [InternetAddress('10.0.0.5')],
      );
      final repository = MangayomiRepository.fromUrl(
        'https://repo.example/manga/',
      );

      await expectLater(service.fetch(repository), throwsFormatException);
      expect(requestCount, 0);
      service.dispose();
    });

    test('rejects mixed public and private DNS results', () async {
      var requestCount = 0;
      final service = MangayomiRepositoryCatalogueService(
        client: MockClient((request) async {
          requestCount++;
          return http.Response('[]', 200);
        }),
        lookupHost: (_) async => [
          InternetAddress('93.184.216.34'),
          InternetAddress('192.168.1.10'),
        ],
      );
      final repository = MangayomiRepository.fromUrl(
        'https://repo.example/manga/',
      );

      await expectLater(service.fetch(repository), throwsFormatException);
      expect(requestCount, 0);
      service.dispose();
    });

    test('allows public DNS results to reach the HTTP client', () async {
      var requestCount = 0;
      final service = MangayomiRepositoryCatalogueService(
        client: MockClient((request) async {
          requestCount++;
          return http.Response('', 404);
        }),
        lookupHost: (_) async => [InternetAddress('93.184.216.34')],
      );
      final repository = MangayomiRepository.fromUrl(
        'https://repo.example/manga/',
      );

      await expectLater(service.fetch(repository), throwsFormatException);
      expect(requestCount, 2);
      service.dispose();
    });

    test('rejects non-standard repository HTTPS ports', () {
      expect(
        () => MangayomiRepository.fromUrl(
          'https://repo.example:8443/manga/',
        ),
        throwsFormatException,
      );
    });
    test('rejects repository URLs containing credentials', () {
      expect(
        () => MangayomiRepository.fromUrl(
          'https://user:password@repo.example/manga/',
        ),
        throwsFormatException,
      );
    });

    test('rejects repository URLs containing query strings', () {
      expect(
        () => MangayomiRepository.fromUrl(
          'https://repo.example/manga/?token=secret',
        ),
        throwsFormatException,
      );
    });

    test('rejects repository URLs containing fragments', () {
      expect(
        () => MangayomiRepository.fromUrl(
          'https://repo.example/manga/#index',
        ),
        throwsFormatException,
      );
    });

    test('normalizes both supported index URLs to their directory', () {
      for (final indexName in ['index.json', 'manga_index.json']) {
        final repository = MangayomiRepository.fromUrl(
          'https://repo.example/manga/$indexName',
        );

        expect(repository.url.toString(), 'https://repo.example/manga/');
        expect(
          repository.indexUrls.map((uri) => uri.toString()).toList(),
          [
            'https://repo.example/manga/index.json',
            'https://repo.example/manga/manga_index.json',
          ],
        );
      }
    });

    test('builds both supported index URLs from a repository directory', () {
      final repository = MangayomiRepository.fromUrl(
        'https://repo.example/manga/',
      );

      expect(
        repository.indexUrls.map((uri) => uri.toString()).toList(),
        [
          'https://repo.example/manga/index.json',
          'https://repo.example/manga/manga_index.json',
        ],
      );
    });

});
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:anime_friends/features/manga/extensions/data/manga_extension_repository_service.dart';
import 'package:anime_friends/features/manga/extensions/domain/manga_extension_manifest.dart';

Map<String, dynamic> manifest(
  String id, {
  String version = '1.0.0',
  String packageUrl = 'packages/test.zip',
}) {
  return {
    'id': id,
    'name': id,
    'version': version,
    'language': 'en',
    'description': 'Test extension metadata',
    'packageUrl': packageUrl,
    'sha256': List.filled(64, 'a').join(),
    'apiVersion': 1,
    'capabilities': [
      'manga.search',
      'manga.chapters',
      'manga.pages',
    ],
  };
}

class _StreamingClient extends http.BaseClient {
  _StreamingClient(this.chunks);

  final List<List<int>> chunks;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(
      Stream.fromIterable(chunks),
      200,
      contentLength: null,
    );
  }
}

void main() {
  group('MangaExtensionRepository URL validation', () {
    test('accepts public HTTPS URLs', () {
      expect(
        () => MangaExtensionRepository.fromUrl(
          'https://repo.example/index.json',
        ),
        returnsNormally,
      );
    });

    test('rejects non-HTTPS URLs', () {
      expect(
        () => MangaExtensionRepository.fromUrl(
          'http://repo.example/index.json',
        ),
        throwsFormatException,
      );
    });

    test('rejects localhost and private IPv4 addresses', () {
      for (final url in [
        'https://localhost/index.json',
        'https://127.0.0.1/index.json',
        'https://10.0.0.1/index.json',
        'https://192.168.1.10/index.json',
        'https://172.16.0.1/index.json',
        'https://169.254.1.1/index.json',
      ]) {
        expect(
          () => MangaExtensionRepository.fromUrl(url),
          throwsFormatException,
          reason: url,
        );
      }
    });

    test('rejects loopback and private IPv6 addresses', () {
      for (final url in [
        'https://[::1]/index.json',
        'https://[fc00::1]/index.json',
        'https://[fe80::1]/index.json',
      ]) {
        expect(
          () => MangaExtensionRepository.fromUrl(url),
          throwsFormatException,
          reason: url,
        );
      }
    });
  });

  group('MangaExtensionManifest URL validation', () {
    test('rejects a private package URL', () {
      expect(
        () => MangaExtensionManifest.fromJson(
          manifest(
            'mangafire',
            packageUrl: 'https://127.0.0.1/package.zip',
          ),
          repositoryUri: Uri.parse('https://repo.example/index.json'),
        ),
        throwsFormatException,
      );
    });

    test('rejects a non-HTTPS package URL', () {
      expect(
        () => MangaExtensionManifest.fromJson(
          manifest(
            'mangafire',
            packageUrl: 'http://repo.example/package.zip',
          ),
          repositoryUri: Uri.parse('https://repo.example/index.json'),
        ),
        throwsFormatException,
      );
    });
  });

  group('MangaExtensionRepositoryService', () {
    test('accepts only MangaFire and Comix manifests', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'formatVersion': 1,
            'extensions': [
              manifest('mangafire'),
              manifest('comix'),
              manifest('another-extension'),
            ],
          }),
          200,
        );
      });

      final service = MangaExtensionRepositoryService(client: client);
      final repository = MangaExtensionRepository.fromUrl(
        'https://repo.example/index.json',
      );

      final result = await service.fetch(repository);

      expect(
        result.extensions.map((item) => item.id).toSet(),
        {'mangafire', 'comix'},
      );
      expect(result.errors, hasLength(1));
      expect(result.errors.single, contains('another-extension'));

      service.dispose();
    });

    test('rejects duplicate extension IDs', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'formatVersion': 1,
            'extensions': [
              manifest('mangafire'),
              manifest('mangafire', version: '2.0.0'),
            ],
          }),
          200,
        );
      });

      final service = MangaExtensionRepositoryService(client: client);
      final repository = MangaExtensionRepository.fromUrl(
        'https://repo.example/index.json',
      );

      final result = await service.fetch(repository);

      expect(result.extensions, hasLength(1));
      expect(result.errors, hasLength(1));
      expect(
        result.errors.single,
        contains('Duplicate extension ID'),
      );

      service.dispose();
    });

    test('rejects oversized streamed responses', () async {
      final client = _StreamingClient([
        List<int>.filled(600 * 1024, 65),
        List<int>.filled(500 * 1024, 66),
      ]);

      final service = MangaExtensionRepositoryService(client: client);
      final repository = MangaExtensionRepository.fromUrl(
        'https://repo.example/index.json',
      );

      await expectLater(
        service.fetch(repository),
        throwsFormatException,
      );

      service.dispose();
    });

    test('rejects unsupported repository index formats', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'formatVersion': 2,
            'extensions': [],
          }),
          200,
        );
      });

      final service = MangaExtensionRepositoryService(client: client);
      final repository = MangaExtensionRepository.fromUrl(
        'https://repo.example/index.json',
      );

      await expectLater(
        service.fetch(repository),
        throwsFormatException,
      );

      service.dispose();
    });
  });
}

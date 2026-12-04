import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anime_friends/features/manga/extensions/data/adapters/manga_extension_http_client.dart';

class FakeHttpAdapter implements HttpClientAdapter {
  FakeHttpAdapter({
    required this.statusCode,
    required this.body,
    this.responseHeaders = const {},
  });

  final int statusCode;
  final String body;
  final Map<String, List<String>> responseHeaders;
  RequestOptions? lastOptions;
  int requestCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastOptions = options;
    requestCount++;

    return ResponseBody.fromString(
      body,
      statusCode,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
        ...responseHeaders,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('MangaExtensionHttpClient', () {
    test('parses a JSON object', () async {
      final dio = Dio()
        ..httpClientAdapter = FakeHttpAdapter(
          statusCode: 200,
          body: '{"items":[{"id":"one"}]}',
        );

      final client = MangaExtensionHttpClient(
        allowedHosts: {'api.example.org'},
        dio: dio,
      );

      final result = await client.getJson(
        Uri.https('api.example.org', '/manga'),
      );

      expect(result, isA<Map>());
      expect((result as Map)['items'], isA<List>());
      client.close();
    });

    test('parses a JSON list', () async {
      final dio = Dio()
        ..httpClientAdapter = FakeHttpAdapter(
          statusCode: 200,
          body: '[{"id":"one"}]',
        );

      final client = MangaExtensionHttpClient(
        allowedHosts: {'api.example.org'},
        dio: dio,
      );

      final result = await client.getJson(
        Uri.https('api.example.org', '/manga'),
      );

      expect(result, isA<List>());
      client.close();
    });

    test('rejects non-HTTPS URLs before making a request', () async {
      final client = MangaExtensionHttpClient(
        allowedHosts: {'api.example.org'},
      );

      await expectLater(
        client.getJson(Uri.http('api.example.org', '/manga')),
        throwsA(isA<MangaExtensionHttpException>()),
      );

      client.close();
    });

    test('rejects hosts outside the allowlist', () async {
      final client = MangaExtensionHttpClient(
        allowedHosts: {'api.example.org'},
      );

      await expectLater(
        client.getJson(Uri.https('untrusted.example.org', '/manga')),
        throwsA(isA<MangaExtensionHttpException>()),
      );

      client.close();
    });

    test('does not follow redirects with an injected Dio client', () async {
      final adapter = FakeHttpAdapter(
        statusCode: 302,
        body: '',
        responseHeaders: {
          'location': ['https://untrusted.example.org/redirected'],
        },
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final client = MangaExtensionHttpClient(
        allowedHosts: {'api.example.org'},
        dio: dio,
      );

      await expectLater(
        client.getJson(Uri.https('api.example.org', '/manga')),
        throwsA(
          isA<MangaExtensionHttpException>().having(
            (error) => error.statusCode,
            'statusCode',
            302,
          ),
        ),
      );

      expect(adapter.lastOptions?.followRedirects, isFalse);
      expect(adapter.lastOptions?.maxRedirects, 0);
      expect(adapter.requestCount, 1);
      client.close();
    });

    test('reports HTTP 403 without attempting a bypass', () async {
      final dio = Dio()
        ..httpClientAdapter = FakeHttpAdapter(
          statusCode: 403,
          body: '{"error":"forbidden"}',
        );

      final client = MangaExtensionHttpClient(
        allowedHosts: {'api.example.org'},
        dio: dio,
      );

      await expectLater(
        client.getJson(Uri.https('api.example.org', '/manga')),
        throwsA(
          isA<MangaExtensionHttpException>().having(
            (error) => error.statusCode,
            'statusCode',
            403,
          ),
        ),
      );

      client.close();
    });

    test('reports HTTP 429 as rate limiting', () async {
      final dio = Dio()
        ..httpClientAdapter = FakeHttpAdapter(
          statusCode: 429,
          body: '{"error":"rate limited"}',
        );

      final client = MangaExtensionHttpClient(
        allowedHosts: {'api.example.org'},
        dio: dio,
      );

      await expectLater(
        client.getJson(Uri.https('api.example.org', '/manga')),
        throwsA(
          isA<MangaExtensionHttpException>().having(
            (error) => error.statusCode,
            'statusCode',
            429,
          ),
        ),
      );

      client.close();
    });
  });
}

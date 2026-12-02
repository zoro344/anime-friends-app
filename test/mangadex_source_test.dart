import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anime_friends/features/manga/data/mangadex/mangadex_source.dart';
import 'package:anime_friends/features/manga/domain/manga_source.dart';
import 'package:anime_friends/features/manga/domain/models/manga_source_models.dart';

Dio createFakeDio(
  List<RequestOptions> requests,
  Map<String, dynamic> Function(RequestOptions request) response,
) {
  final dio = Dio(
    BaseOptions(baseUrl: 'https://api.mangadex.org'),
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        requests.add(options);
        handler.resolve(
          Response<Map<String, dynamic>>(
            requestOptions: options,
            data: response(options),
          ),
        );
      },
    ),
  );

  return dio;
}

void main() {
  group('MangaDexSource', () {
    test('search uses safe English catalogue filters', () async {
      final requests = <RequestOptions>[];
      final source = MangaDexSource(
        dio: createFakeDio(
          requests,
          (_) => {
            'data': [
              {
                'id': 'manga-1',
                'attributes': {
                  'title': {'en': 'Test Manga'},
                  'description': {'en': 'A test description'},
                  'status': 'ongoing',
                },
                'relationships': [
                  {
                    'type': 'cover_art',
                    'attributes': {'fileName': 'cover.jpg'},
                  },
                ],
              },
            ],
          },
        ),
      );

      final results = await source.searchManga('  test manga  ');

      expect(results, hasLength(1));
      expect(results.single.title, 'Test Manga');
      expect(results.single.sourceId, 'mangadex');
      expect(results.single.coverUrl, contains('cover.jpg'));

      final request = requests.single;
      expect(request.queryParameters['title'], 'test manga');
      expect(request.queryParameters['contentRating[]'], ['safe']);
      expect(
        request.queryParameters['availableTranslatedLanguage[]'],
        ['en'],
      );
    });

    test('chapter search parses chapter numbers and titles', () async {
      final requests = <RequestOptions>[];
      final source = MangaDexSource(
        dio: createFakeDio(
          requests,
          (_) => {
            'data': [
              {
                'id': 'chapter-1',
                'attributes': {
                  'chapter': '1.5',
                  'title': 'The Beginning',
                },
              },
            ],
          },
        ),
      );

      final chapters = await source.getChapters('manga-1');

      expect(chapters, hasLength(1));
      expect(chapters.single.id, 'chapter-1');
      expect(chapters.single.mangaSourceId, 'manga-1');
      expect(chapters.single.chapterNumber, 1.5);
      expect(chapters.single.title, 'Chapter 1.5 - The Beginning');

      expect(requests.single.path, '/manga/manga-1/feed');
      expect(requests.single.queryParameters['contentRating[]'], ['safe']);
      expect(
        requests.single.queryParameters['translatedLanguage[]'],
        ['en'],
      );
    });

    test('reader prefers data-saver pages on an allowed host', () async {
      final requests = <RequestOptions>[];
      final source = MangaDexSource(
        dio: createFakeDio(
          requests,
          (_) => {
            'baseUrl': 'https://uploads.mangadex.network',
            'chapter': {
              'hash': 'test-hash',
              'dataSaver': ['page-1.webp', 'page-2.webp'],
              'data': ['page-1.jpg', 'page-2.jpg'],
            },
          },
        ),
      );

      final pages = await source.getPages(
        const MangaChapter(
          id: 'chapter-1',
          mangaSourceId: 'manga-1',
          title: 'Chapter 1',
          chapterNumber: 1,
        ),
      );

      expect(pages, hasLength(2));
      expect(pages.first.pageNumber, 1);
      expect(
        pages.first.imageUrl,
        'https://uploads.mangadex.network/data-saver/test-hash/page-1.webp',
      );
      expect(requests.single.path, '/at-home/server/chapter-1');
    });

    test('reader rejects an untrusted image host', () async {
      final source = MangaDexSource(
        dio: createFakeDio(
          [],
          (_) => {
            'baseUrl': 'https://example.com',
            'chapter': {
              'hash': 'test-hash',
              'data': ['page-1.jpg'],
              'dataSaver': [],
            },
          },
        ),
      );

      expect(
        () => source.getPages(
          const MangaChapter(
            id: 'chapter-1',
            mangaSourceId: 'manga-1',
            title: 'Chapter 1',
            chapterNumber: 1,
          ),
        ),
        throwsA(isA<MangaSourceException>()),
      );
    });

    test('rejects an empty manga ID for chapter requests', () async {
      final requests = <RequestOptions>[];
      final source = MangaDexSource(
        dio: createFakeDio(requests, (_) => {'data': []}),
      );

      await expectLater(
        source.getChapters('  '),
        throwsA(isA<MangaSourceException>()),
      );

      expect(requests, isEmpty);
    });

    test('chapter pagination stops after the final partial page', () async {
      final requests = <RequestOptions>[];
      final source = MangaDexSource(
        dio: createFakeDio(requests, (request) {
          final offset = request.queryParameters['offset'] as int;
          final count = offset == 0 ? 100 : 1;

          return {
            'data': List.generate(
              count,
              (index) {
                final number = offset + index + 1;
                return {
                  'id': 'chapter-$number',
                  'attributes': {
                    'chapter': '$number',
                    'title': 'Chapter $number',
                  },
                };
              },
            ),
          };
        }),
      );

      final chapters = await source.getChapters('manga-1');

      expect(chapters, hasLength(101));
      expect(
        requests.map((request) => request.queryParameters['offset']),
        [0, 100],
      );
    });

    test('reader falls back to full-quality pages', () async {
      final source = MangaDexSource(
        dio: createFakeDio(
          [],
          (_) => {
            'baseUrl': 'https://uploads.mangadex.network',
            'chapter': {
              'hash': 'test-hash',
              'dataSaver': [],
              'data': ['page-1.jpg'],
            },
          },
        ),
      );

      final pages = await source.getPages(
        const MangaChapter(
          id: 'chapter-1',
          mangaSourceId: 'manga-1',
          title: 'Chapter 1',
          chapterNumber: 1,
        ),
      );

      expect(pages, hasLength(1));
      expect(
        pages.single.imageUrl,
        'https://uploads.mangadex.network/data/test-hash/page-1.jpg',
      );
    });

    test('reader rejects an HTTP image host', () async {
      final source = MangaDexSource(
        dio: createFakeDio(
          [],
          (_) => {
            'baseUrl': 'http://uploads.mangadex.network',
            'chapter': {
              'hash': 'test-hash',
              'data': ['page-1.jpg'],
              'dataSaver': [],
            },
          },
        ),
      );

      await expectLater(
        source.getPages(
          const MangaChapter(
            id: 'chapter-1',
            mangaSourceId: 'manga-1',
            title: 'Chapter 1',
            chapterNumber: 1,
          ),
        ),
        throwsA(isA<MangaSourceException>()),
      );
    });

  });
}

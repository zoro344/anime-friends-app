import 'package:flutter_test/flutter_test.dart';
import 'package:anime_friends/features/manga/extensions/data/adapters/comix_response_parser.dart';
import 'package:anime_friends/features/manga/extensions/data/adapters/mangafire_response_parser.dart';

void main() {
  group('MangaFireResponseParser', () {
    const parser = MangaFireResponseParser();

    test('parses API search results and allows ecchi tags', () {
      final results = parser.parseSearch({
        'results': [
          {
            'id': 'mf-1',
            'title': 'Safe Manga',
            'img': 'https://img.example.org/cover.jpg',
            'contentRating': 'safe',
          },
          {
            'id': 'mf-2',
            'title': 'Ecchi Manga',
            'genres': ['Action', 'Ecchi'],
          },
          {
            'id': 'mf-3',
            'title': 'Unknown Rating',
          },
          {
            'id': 'mf-4',
            'title': 'Pornographic Manga',
            'genres': ['Pornographic'],
          },
          {
            'id': 'mf-5',
            'title': 'Hentai Manga',
            'contentRating': 'hentai',
          },
        ],
      });

      expect(results, hasLength(3));
      expect(results.map((item) => item.id),
          containsAll(['mf-1', 'mf-2', 'mf-3']));
      expect(results.map((item) => item.id),
          isNot(contains('mf-4')));
      expect(results.map((item) => item.id),
          isNot(contains('mf-5')));
      expect(results.first.sourceId, 'mangafire');
      expect(results.first.coverUrl, 'https://img.example.org/cover.jpg');
    });

    test('parses the API chapter array', () {
      final chapters = parser.parseChapters(
        [
          {
            'chapterId': 'chapter-1',
            'number': 12,
            'title': 'The Journey',
          },
          {
            'chapterId': 'chapter-2',
            'number': '12.5',
          },
        ],
        mangaSourceId: 'mf-1',
      );

      expect(chapters, hasLength(2));
      expect(chapters.first.id, 'chapter-1');
      expect(chapters.first.mangaSourceId, 'mf-1');
      expect(chapters.first.title, 'The Journey');
      expect(chapters.last.chapterNumber, 12.5);
    });

    test('parses the API page URL array and accepts HTTPS only', () {
      final pages = parser.parsePages([
        'https://img.example.org/1.jpg',
        'http://img.example.org/2.jpg',
        'https://img.example.org/3.jpg',
      ]);

      expect(pages, hasLength(2));
      expect(pages.first.pageNumber, 1);
      expect(pages.last.imageUrl, 'https://img.example.org/3.jpg');
    });
  });

  group('ComixResponseParser', () {
    const parser = ComixResponseParser();

    test('parses API search results and allows ecchi tags', () {
      final results = parser.parseSearch({
        'results': [
          {
            'id': 'cx-1',
            'title': 'Safe Comix',
            'img': 'https://cdn.example.org/cover.jpg',
            'contentRating': 'safe',
          },
          {
            'id': 'cx-2',
            'title': 'Ecchi Comix',
            'genres': ['Comedy', 'Ecchi'],
          },
          {
            'id': 'cx-3',
            'title': 'Pornographic Comix',
            'genres': ['Pornographic'],
          },
          {
            'id': 'cx-4',
            'title': 'Hentai Comix',
            'contentRating': 'hentai',
          },
        ],
      });

      expect(results, hasLength(2));
      expect(results.map((item) => item.id),
          containsAll(['cx-1', 'cx-2']));
      expect(results.first.sourceId, 'comix');
      expect(results.first.coverUrl, 'https://cdn.example.org/cover.jpg');
    });

    test('parses the API chapter list', () {
      final chapters = parser.parseChapters(
        {
          'result': {
            'items': [
              {
                'id': 'chapter-1',
                'number': 7,
                'title': 'Arrival',
              },
            ],
          },
        },
        mangaSourceId: 'cx-1',
      );

      expect(chapters, hasLength(1));
      expect(chapters.first.id, 'chapter-1');
      expect(chapters.first.mangaSourceId, 'cx-1');
      expect(chapters.first.chapterNumber, 7);
    });

    test('parses the API images array and accepts HTTPS only', () {
      final pages = parser.parsePages({
        'images': [
          {'url': 'https://cdn.example.org/page-1.jpg'},
          {'url': 'http://cdn.example.org/page-2.jpg'},
        ],
      });

      expect(pages, hasLength(1));
      expect(pages.first.imageUrl, 'https://cdn.example.org/page-1.jpg');
    });
  });
}

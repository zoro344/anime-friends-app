import 'package:flutter_test/flutter_test.dart';
import 'package:anime_friends/features/manga/domain/manga_source.dart';
import 'package:anime_friends/features/manga/domain/models/manga_source_models.dart';
import 'package:anime_friends/features/manga/extensions/data/adapters/comix_source_adapter.dart';
import 'package:anime_friends/features/manga/extensions/data/adapters/manga_extension_transport.dart';
import 'package:anime_friends/features/manga/extensions/data/adapters/mangafire_source_adapter.dart';

class FakeMangaExtensionTransport implements MangaExtensionTransport {
  FakeMangaExtensionTransport(this.sourceId);
  final String sourceId;
  String? searchedQuery;
  String? requestedMangaId;
  MangaChapter? requestedChapter;

  List<MangaSearchResult> get searchResult => [
    MangaSearchResult(
      sourceId: sourceId,
      id: 'manga-1',
      title: 'Test Manga',
      coverUrl: null,
      description: '',
      status: '',
    ),
  ];

  final chapterResult = <MangaChapter>[
    const MangaChapter(
      id: 'chapter-1',
      mangaSourceId: 'manga-1',
      title: 'Chapter 1',
      chapterNumber: 1,
    ),
  ];

  final pageResult = <MangaPage>[
    MangaPage(
      pageNumber: 1,
      imageUrl: 'https://example.org/page-1.jpg',
    ),
  ];

  @override
  Future<List<MangaSearchResult>> search(String query) async {
    searchedQuery = query;
    return searchResult;
  }

  @override
  Future<List<MangaChapter>> chapters(String mangaSourceId) async {
    requestedMangaId = mangaSourceId;
    return chapterResult;
  }

  @override
  Future<List<MangaPage>> pages(MangaChapter chapter) async {
    requestedChapter = chapter;
    return pageResult;
  }
}

void main() {
  final adapters = <String, MangaSource Function(MangaExtensionTransport?)>{
    'MangaFire': (transport) => MangaFireSourceAdapter(transport: transport),
    'Comix': (transport) => ComixSourceAdapter(transport: transport),
  };

  for (final entry in adapters.entries) {
    group('${entry.key} adapter', () {
      test('reports unconfigured when no transport is supplied', () {
        final adapter = entry.value(null) as MangaExtensionAdapterStatus;

        expect(adapter.isConfigured, isFalse);
      });

      test('returns empty results for a blank search without transport', () async {
        final adapter = entry.value(null);

        expect(await adapter.searchManga('   '), isEmpty);
      });

      test('reports a clear error when searching without transport', () {
        final adapter = entry.value(null);

        expect(
          () => adapter.searchManga('Test Manga'),
          throwsA(isA<MangaExtensionNotConfiguredException>()),
        );
      });

      test('reports a clear error when loading chapters without transport', () {
        final adapter = entry.value(null);

        expect(
          () => adapter.getChapters('manga-1'),
          throwsA(isA<MangaExtensionNotConfiguredException>()),
        );
      });

      test('reports a clear error when loading pages without transport', () {
        final adapter = entry.value(null);
        const chapter = MangaChapter(
          id: 'chapter-1',
          mangaSourceId: 'manga-1',
          title: 'Chapter 1',
          chapterNumber: 1,
        );

        expect(
          () => adapter.getPages(chapter),
          throwsA(isA<MangaExtensionNotConfiguredException>()),
        );
      });

      test('delegates search, chapters and pages to its transport', () async {
        final unconfiguredAdapter = entry.value(null);
        final transport =
            FakeMangaExtensionTransport(unconfiguredAdapter.id);
        final adapter = entry.value(transport);

        expect(
          (adapter as MangaExtensionAdapterStatus).isConfigured,
          isTrue,
        );

        final results = await adapter.searchManga('  Test Manga  ');
        expect(results, hasLength(1));
        expect(transport.searchedQuery, 'Test Manga');

        final chapters = await adapter.getChapters('manga-1');
        expect(chapters, hasLength(1));
        expect(transport.requestedMangaId, 'manga-1');

        final pages = await adapter.getPages(chapters.first);
        expect(pages, hasLength(1));
        expect(pages.first.imageUrl, 'https://example.org/page-1.jpg');
        expect(transport.requestedChapter, same(chapters.first));
      });
    });
  }
}

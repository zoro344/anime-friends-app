import 'package:flutter_test/flutter_test.dart';
import 'package:anime_friends/features/manga/domain/manga_source.dart';
import 'package:anime_friends/features/manga/domain/manga_source_registry.dart';
import 'package:anime_friends/features/manga/domain/models/manga_source_models.dart';

class FakeMangaSource implements MangaSource {
  @override
  final String id;

  @override
  String get name => id;

  @override
  String get version => '1.0.0';

  final bool shouldFail;
  final List<String> receivedQueries = [];

  FakeMangaSource(this.id, {this.shouldFail = false});

  @override
  Future<List<MangaSearchResult>> searchManga(String query) async {
    receivedQueries.add(query);
    if (shouldFail) throw Exception('Search failed');
    return [
      MangaSearchResult(
        sourceId: id,
        id: 'result-1',
        title: 'Test Manga',
        coverUrl: null,
        description: '',
        status: 'ongoing',
      ),
    ];
  }

  @override
  Future<List<MangaChapter>> getChapters(String mangaSourceId) async => [];

  @override
  Future<List<MangaPage>> getPages(MangaChapter chapter) async => [];
}

void main() {
  group('MangaSourceRegistry', () {
    test('registers and retrieves a source', () {
      final registry = MangaSourceRegistry();
      final source = FakeMangaSource('test');

      registry.register(source);

      expect(registry.getSource('test'), same(source));
      expect(registry.sources, hasLength(1));
      expect(registry.isEmpty, isFalse);
    });

    test('rejects an empty source ID', () {
      final registry = MangaSourceRegistry();

      expect(
        () => registry.register(FakeMangaSource('  ')),
        throwsArgumentError,
      );
    });

    test('rejects duplicate source IDs', () {
      final registry = MangaSourceRegistry();
      registry.register(FakeMangaSource('test'));

      expect(
        () => registry.register(FakeMangaSource('test')),
        throwsStateError,
      );
    });

    test('returns no outcomes for an empty query', () async {
      final registry = MangaSourceRegistry()
        ..register(FakeMangaSource('test'));

      expect(await registry.searchAll('   '), isEmpty);
    });

    test('trims the query before searching', () async {
      final registry = MangaSourceRegistry();
      final source = FakeMangaSource('test');
      registry.register(source);

      final outcomes = await registry.searchAll('  naruto  ');

      expect(source.receivedQueries, ['naruto']);
      expect(outcomes, hasLength(1));
      expect(outcomes.single.results, hasLength(1));
      expect(outcomes.single.hasError, isFalse);
    });

    test('keeps other sources working when one source fails', () async {
      final registry = MangaSourceRegistry()
        ..register(FakeMangaSource('working'))
        ..register(FakeMangaSource('failing', shouldFail: true));

      final outcomes = await registry.searchAll('naruto');

      expect(outcomes, hasLength(2));
      expect(outcomes.where((item) => item.hasError), hasLength(1));
      expect(
        outcomes.where((item) => !item.hasError).single.results,
        hasLength(1),
      );
      expect(
        outcomes.where((item) => item.hasError).single.results,
        isEmpty,
      );
    });

    test('unregister removes a source', () {
      final registry = MangaSourceRegistry()
        ..register(FakeMangaSource('test'));

      registry.unregister('test');

      expect(registry.getSource('test'), isNull);
      expect(registry.isEmpty, isTrue);
    });

    test('clear removes all sources', () {
      final registry = MangaSourceRegistry()
        ..register(FakeMangaSource('one'))
        ..register(FakeMangaSource('two'));

      registry.clear();

      expect(registry.sources, isEmpty);
      expect(registry.isEmpty, isTrue);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:anime_friends/features/manga/domain/manga_title_matcher.dart';
import 'package:anime_friends/features/manga/domain/models/manga_source_models.dart';

MangaSearchResult result(String id, String title) {
  return MangaSearchResult(
    sourceId: 'mangadex',
    id: id,
    title: title,
    coverUrl: null,
    description: '',
    status: 'ongoing',
  );
}

void main() {
  group('findUniqueExactTitleMatch', () {
    test('returns the only exact title match', () {
      final match = result('one', 'Solo Leveling');

      expect(
        findUniqueExactTitleMatch('Solo Leveling', [match]),
        same(match),
      );
    });

    test('does not select when multiple exact matches exist', () {
      final matches = [
        result('one', 'Naruto'),
        result('two', 'Naruto'),
      ];

      expect(findUniqueExactTitleMatch('Naruto', matches), isNull);
    });

    test('returns null when there is no exact match', () {
      final matches = [
        result('one', 'Naruto Shippuden'),
        result('two', 'Boruto'),
      ];

      expect(findUniqueExactTitleMatch('Naruto', matches), isNull);
    });

    test('ignores case and punctuation differences', () {
      final match = result('one', 'SPY x FAMILY!');

      expect(
        findUniqueExactTitleMatch('Spy-X Family', [match]),
        same(match),
      );
    });
  });
}

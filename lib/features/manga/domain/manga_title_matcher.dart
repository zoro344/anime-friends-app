import 'models/manga_source_models.dart';

MangaSearchResult? findUniqueExactTitleMatch(
  String query,
  Iterable<MangaSearchResult> matches,
) {
  final normalizedQuery = _normalizeTitle(query);
  if (normalizedQuery.isEmpty) return null;

  final exactMatches = matches
      .where((match) => _normalizeTitle(match.title) == normalizedQuery)
      .take(2)
      .toList(growable: false);

  return exactMatches.length == 1 ? exactMatches.single : null;
}

String _normalizeTitle(String value) {
  return value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '');
}

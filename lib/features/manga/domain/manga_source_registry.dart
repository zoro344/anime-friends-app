import 'manga_source.dart';
import 'models/manga_source_models.dart';

class MangaSourceSearchOutcome {
  final MangaSource source;
  final List<MangaSearchResult> results;
  final Object? error;

  const MangaSourceSearchOutcome({
    required this.source,
    required this.results,
    this.error,
  });

  bool get hasError => error != null;
}

class MangaSourceRegistry {
  final Map<String, MangaSource> _sources = {};

  List<MangaSource> get sources =>
      List.unmodifiable(_sources.values);

  bool get isEmpty => _sources.isEmpty;

  void register(MangaSource source) {
    final id = source.id.trim();

    if (id.isEmpty) {
      throw ArgumentError('Source ID cannot be empty.');
    }

    if (_sources.containsKey(id)) {
      throw StateError('Source already registered: $id');
    }

    _sources[id] = source;
  }

  MangaSource? getSource(String id) => _sources[id];

  Future<List<MangaSourceSearchOutcome>> searchAll(
    String query,
  ) async {
    final term = query.trim();
    if (term.isEmpty) return [];

    final registeredSources = List<MangaSource>.of(_sources.values);

    return Future.wait(
      registeredSources.map((source) async {
        try {
          final results = await source.searchManga(term);
          return MangaSourceSearchOutcome(
            source: source,
            results: results,
          );
        } catch (error) {
          return MangaSourceSearchOutcome(
            source: source,
            results: const [],
            error: error,
          );
        }
      }),
    );
  }

  void unregister(String id) {
    _sources.remove(id);
  }

  void clear() {
    _sources.clear();
  }
}

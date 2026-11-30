import 'manga_source.dart';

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

  void unregister(String id) {
    _sources.remove(id);
  }

  void clear() {
    _sources.clear();
  }
}

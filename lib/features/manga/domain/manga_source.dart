import 'models/manga_source_models.dart';

abstract interface class MangaSource {
  String get id;
  String get name;
  String get version;

  Future<List<MangaSearchResult>> searchManga(String query);

  Future<List<MangaChapter>> getChapters(String mangaSourceId);

  Future<List<MangaPage>> getPages(MangaChapter chapter);
}

class MangaSourceException implements Exception {
  final String sourceId;
  final String message;
  final Object? cause;

  const MangaSourceException({
    required this.sourceId,
    required this.message,
    this.cause,
  });

  @override
  String toString() => 'MangaSourceException($sourceId): $message';
}

import '../../../domain/models/manga_source_models.dart';

abstract interface class MangaExtensionAdapterStatus {
  bool get isConfigured;
}

abstract interface class MangaExtensionTransport {
  Future<List<MangaSearchResult>> search(String query);

  Future<List<MangaChapter>> chapters(String mangaSourceId);

  Future<List<MangaPage>> pages(MangaChapter chapter);
}

class MangaExtensionNotConfiguredException implements Exception {
  const MangaExtensionNotConfiguredException(this.sourceName);

  final String sourceName;

  @override
  String toString() =>
      '$sourceName is installed, but its authorized source transport is not configured.';
}

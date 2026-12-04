import '../../../domain/manga_source.dart';
import '../../../domain/models/manga_source_models.dart';
import 'manga_extension_transport.dart';

class MangaFireSourceAdapter implements MangaSource, MangaExtensionAdapterStatus {
  MangaFireSourceAdapter({MangaExtensionTransport? transport})
      : _transport = transport;

  final MangaExtensionTransport? _transport;

  @override
  bool get isConfigured => _transport != null;

  @override
  String get id => 'mangafire';

  @override
  String get name => 'MangaFire';

  @override
  String get version => '1.0.0';

  MangaExtensionTransport get _readyTransport =>
      _transport ?? (throw const MangaExtensionNotConfiguredException('MangaFire'));

  @override
  Future<List<MangaSearchResult>> searchManga(String query) {
    final term = query.trim();
    if (term.isEmpty) return Future.value([]);
    return _readyTransport.search(term);
  }

  @override
  Future<List<MangaChapter>> getChapters(String mangaSourceId) {
    return _readyTransport.chapters(mangaSourceId);
  }

  @override
  Future<List<MangaPage>> getPages(MangaChapter chapter) {
    if (chapter.mangaSourceId.isEmpty) {
      throw ArgumentError('Chapter must include its MangaFire manga ID.');
    }
    return _readyTransport.pages(chapter);
  }
}

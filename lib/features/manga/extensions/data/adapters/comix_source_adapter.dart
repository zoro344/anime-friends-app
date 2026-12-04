import '../../../domain/manga_source.dart';
import '../../../domain/models/manga_source_models.dart';
import 'manga_extension_transport.dart';

class ComixSourceAdapter implements MangaSource, MangaExtensionAdapterStatus {
  ComixSourceAdapter({MangaExtensionTransport? transport})
      : _transport = transport;

  final MangaExtensionTransport? _transport;

  @override
  bool get isConfigured => _transport != null;

  @override
  String get id => 'comix';

  @override
  String get name => 'Comix';

  @override
  String get version => '1.0.0';

  MangaExtensionTransport get _readyTransport =>
      _transport ?? (throw const MangaExtensionNotConfiguredException('Comix'));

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
      throw ArgumentError('Chapter must include its Comix manga ID.');
    }
    return _readyTransport.pages(chapter);
  }
}

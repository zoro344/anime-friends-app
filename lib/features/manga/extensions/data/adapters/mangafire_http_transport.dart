import '../../../domain/models/manga_source_models.dart';
import 'manga_extension_http_client.dart';
import 'manga_extension_transport.dart';
import 'mangafire_response_parser.dart';

class MangaFireHttpTransport implements MangaExtensionTransport {
  MangaFireHttpTransport({
    required Uri baseUri,
    MangaExtensionHttpClient? client,
    this.maxPages = 20,
  })  : _baseUri = baseUri,
        _client = client ??
            MangaExtensionHttpClient(allowedHosts: {baseUri.host}) {
    if (baseUri.scheme != 'https' ||
        baseUri.host.isEmpty ||
        baseUri.userInfo.isNotEmpty) {
      throw ArgumentError('MangaFire API URL must use HTTPS.');
    }
    if (maxPages < 1) {
      throw ArgumentError.value(maxPages, 'maxPages');
    }
  }

  final Uri _baseUri;
  final MangaExtensionHttpClient _client;
  final int maxPages;
  final MangaFireResponseParser _parser = const MangaFireResponseParser();

  Uri _endpoint(String path) =>
      _baseUri.replace(path: path, query: null, fragment: null);

  int _lastPage(Object? payload, int currentPage) {
    if (payload is! Map) return currentPage;
    final value = payload['totalPages'] ?? payload['total_pages'];
    final parsed = value is num ? value.toInt() : int.tryParse('$value');
    return (parsed ?? currentPage).clamp(1, maxPages).toInt();
  }

  @override
  Future<List<MangaSearchResult>> search(String query) async {
    final term = query.trim();
    if (term.isEmpty) return [];

    final output = <MangaSearchResult>[];

    for (var page = 1; page <= maxPages; page++) {
      final payload = await _client.getJson(
        _endpoint('/api/search/${Uri.encodeComponent(term)}'),
        queryParameters: {'page': page},
      );

      output.addAll(_parser.parseSearch(payload));

      if (page >= _lastPage(payload, page)) break;
    }

    return output;
  }

  @override
  Future<List<MangaChapter>> chapters(String mangaSourceId) async {
    final id = mangaSourceId.trim();
    if (id.isEmpty) return [];

    final payload = await _client.getJson(
      _endpoint(
        '/api/manga/${Uri.encodeComponent(id)}/chapters/en',
      ),
    );

    return _parser.parseChapters(payload, mangaSourceId: id);
  }

  @override
  Future<List<MangaPage>> pages(MangaChapter chapter) async {
    final id = chapter.id.trim();
    if (id.isEmpty) return [];

    final payload = await _client.getJson(
      _endpoint('/api/chapter/${Uri.encodeComponent(id)}'),
    );

    return _parser.parsePages(payload);
  }
}

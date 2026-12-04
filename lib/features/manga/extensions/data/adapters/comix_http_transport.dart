import '../../../domain/models/manga_source_models.dart';
import 'comix_response_parser.dart';
import 'manga_extension_http_client.dart';
import 'manga_extension_transport.dart';

class ComixHttpTransport implements MangaExtensionTransport {
  ComixHttpTransport({
    required Uri baseUri,
    MangaExtensionHttpClient? client,
    this.maxPages = 20,
  })  : _baseUri = baseUri,
        _client = client ??
            MangaExtensionHttpClient(allowedHosts: {baseUri.host}) {
    if (baseUri.scheme != 'https' ||
        baseUri.host.isEmpty ||
        baseUri.userInfo.isNotEmpty) {
      throw ArgumentError('Comix API URL must use HTTPS.');
    }
    if (maxPages < 1) {
      throw ArgumentError.value(maxPages, 'maxPages');
    }
  }

  final Uri _baseUri;
  final MangaExtensionHttpClient _client;
  final int maxPages;
  final ComixResponseParser _parser = const ComixResponseParser();

  Uri _endpoint(String path) =>
      _baseUri.replace(path: path, query: null, fragment: null);

  int _lastPage(Object? payload, int currentPage) {
    if (payload is! Map) return currentPage;

    final pagination = payload['pagination'];
    if (pagination is Map) {
      final value = pagination['last_page'] ?? pagination['lastPage'];
      final parsed = value is num ? value.toInt() : int.tryParse('$value');
      return (parsed ?? currentPage).clamp(1, maxPages).toInt();
    }

    final result = payload['result'];
    if (result is Map) {
      final nested = result['pagination'];
      if (nested is Map) {
        final value = nested['last_page'] ?? nested['lastPage'];
        final parsed =
            value is num ? value.toInt() : int.tryParse('$value');
        return (parsed ?? currentPage).clamp(1, maxPages).toInt();
      }
    }

    return currentPage;
  }

  @override
  Future<List<MangaSearchResult>> search(String query) async {
    final term = query.trim();
    if (term.isEmpty) return [];

    final output = <MangaSearchResult>[];

    for (var page = 1; page <= maxPages; page++) {
      final payload = await _client.getJson(
        _endpoint('/api/manga/search'),
        queryParameters: {
          'q': term,
          'sfw': 'true',
          'page': page,
        },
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

    final output = <MangaChapter>[];

    for (var page = 1; page <= maxPages; page++) {
      final payload = await _client.getJson(
        _endpoint('/api/manga/${Uri.encodeComponent(id)}/chapters'),
        queryParameters: {
          'page': page,
          'limit': 100,
        },
      );

      output.addAll(
        _parser.parseChapters(payload, mangaSourceId: id),
      );

      if (page >= _lastPage(payload, page)) break;
    }

    return output;
  }

  @override
  Future<List<MangaPage>> pages(MangaChapter chapter) async {
    final id = chapter.id.trim();
    if (id.isEmpty) return [];

    final payload = await _client.getJson(
      _endpoint('/api/manga/read'),
      queryParameters: {
        'chapterId': id,
      },
    );

    return _parser.parsePages(payload);
  }
}

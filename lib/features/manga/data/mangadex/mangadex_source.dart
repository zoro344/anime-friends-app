import 'package:dio/dio.dart';

import '../../domain/manga_source.dart';
import '../../domain/models/manga_source_models.dart';

typedef MangaDexSearchResult = MangaSearchResult;

class MangaDexSource implements MangaSource {
  MangaDexSource({
    Dio? dio,
    Future<bool> Function()? includeSuggestive,
  })  : _includeSuggestive = includeSuggestive ?? _safeOnly,
        _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: 'https://api.mangadex.org',
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 25),
                sendTimeout: const Duration(seconds: 15),
                headers: const {
                  'Accept': 'application/json',
                  'User-Agent': 'AnimeFriends/1.0',
                },
              ),
            );

  final Dio _dio;
  final Future<bool> Function() _includeSuggestive;

  static Future<bool> _safeOnly() async => false;

  Future<List<String>> _contentRatings() async {
    try {
      return await _includeSuggestive()
          ? ['safe', 'suggestive']
          : ['safe'];
    } catch (_) {
      return ['safe'];
    }
  }

  static const int _pageSize = 100;

  @override
  String get id => 'mangadex';

  @override
  String get name => 'MangaDex';

  @override
  String get version => '1.0.0';

  /// Searches MangaDex for safe-rated, English-translated manga.
  Future<List<MangaDexSearchResult>> searchManga(
    String query, {
    int limit = 20,
    int offset = 0,
  }) async {
    final term = query.trim();
    if (term.isEmpty) return [];

    try {
      final contentRatings = await _contentRatings();
      final response = await _dio.get<Map<String, dynamic>>(
        '/manga',
        queryParameters: {
          'title': term,
          'limit': limit.clamp(1, 100),
          'offset': offset < 0 ? 0 : offset,
          'includes[]': ['cover_art'],
          'contentRating[]': contentRatings,
          'availableTranslatedLanguage[]': ['en'],
          'order[relevance]': 'desc',
        },
      );

      final entries = response.data?['data'];
      if (entries is! List) return [];

      return entries
          .whereType<Map<String, dynamic>>()
          .map(_parseSearchResult)
          .whereType<MangaDexSearchResult>()
          .toList(growable: false);
    } on DioException catch (error) {
      throw MangaSourceException(
        sourceId: id,
        message: 'MangaDex search failed: ${_errorMessage(error)}',
        cause: error,
      );
    } catch (error) {
      throw MangaSourceException(
        sourceId: id,
        message: 'Could not read MangaDex search results.',
        cause: error,
      );
    }
  }

  MangaDexSearchResult? _parseSearchResult(
    Map<String, dynamic> item,
  ) {
    final mangaId = item['id'];
    final attributes = item['attributes'];

    if (mangaId is! String ||
        attributes is! Map<String, dynamic>) {
      return null;
    }

    final titleMap = attributes['title'];
    final altTitles = attributes['altTitles'];

    String title = '';

    if (titleMap is Map<String, dynamic>) {
      final englishTitle = titleMap['en'];

      if (englishTitle is String) {
        title = englishTitle;
      } else {
        for (final value in titleMap.values) {
          if (value is String && value.isNotEmpty) {
            title = value;
            break;
          }
        }
      }
    }

    if (title.isEmpty && altTitles is List) {
      for (final entry in altTitles) {
        if (entry is Map<String, dynamic> &&
            entry['en'] is String) {
          title = entry['en'] as String;
          break;
        }
      }
    }

    if (title.isEmpty) title = 'Untitled manga';

    String? coverFile;

    final relationships = item['relationships'];
    if (relationships is List) {
      for (final relationship in relationships) {
        if (relationship is! Map<String, dynamic>) continue;
        if (relationship['type'] != 'cover_art') continue;

        final coverAttributes = relationship['attributes'];
        if (coverAttributes is Map<String, dynamic> &&
            coverAttributes['fileName'] is String) {
          coverFile = coverAttributes['fileName'] as String;
          break;
        }
      }
    }

    final coverUrl = coverFile == null
        ? null
        : 'https://uploads.mangadex.org/covers/'
            '$mangaId/$coverFile.256.jpg';

    final descriptionMap = attributes['description'];
    final description = descriptionMap is Map<String, dynamic>
        ? (descriptionMap['en'] ?? '').toString()
        : '';

    return MangaSearchResult(
      sourceId: id,
      id: mangaId,
      title: title,
      coverUrl: coverUrl,
      description: description,
      status: (attributes['status'] ?? 'unknown').toString(),
    );
  }

  @override
  Future<List<MangaChapter>> getChapters(
    String mangaSourceId,
  ) async {
    final mangaId = mangaSourceId.trim();

    if (mangaId.isEmpty) {
      throw MangaSourceException(
        sourceId: id,
        message: 'MangaDex manga ID is empty.',
      );
    }

    try {
      final contentRatings = await _contentRatings();
      final chapters = <MangaChapter>[];
      final seenChapterIds = <String>{};
      final seenPageSignatures = <String>{};

      var offset = 0;
      int? total;

      while (total == null || offset < total) {
        final response = await _dio.get<Map<String, dynamic>>(
          '/manga/$mangaId/feed',
          queryParameters: {
            'limit': _pageSize,
            'offset': offset,
            'translatedLanguage[]': ['en'],
            'contentRating[]': contentRatings,
            'order[chapter]': 'asc',
            'includes[]': ['scanlation_group'],
          },
        );

        final responseBody = response.data;
        final rawTotal = responseBody?['total'];

        if (rawTotal is num && rawTotal >= 0) {
          total = rawTotal.toInt();
        }

        final entries = responseBody?['data'];
        if (entries is! List || entries.isEmpty) break;

        final pageIds = entries
            .whereType<Map<String, dynamic>>()
            .map((entry) => entry['id'])
            .whereType<String>()
            .toList(growable: false);

        final signature = pageIds.join('|');
        if (signature.isNotEmpty &&
            !seenPageSignatures.add(signature)) {
          break;
        }

        for (final entry in entries) {
          if (entry is! Map<String, dynamic>) continue;

          final chapter = _parseChapter(entry, mangaId);
          if (chapter == null) continue;

          if (seenChapterIds.add(chapter.id)) {
            chapters.add(chapter);
          }
        }

        offset += entries.length;

        if (entries.length < _pageSize) break;
      }

      chapters.sort(
        (a, b) => a.chapterNumber.compareTo(b.chapterNumber),
      );

      return chapters;
    } on DioException catch (error) {
      throw MangaSourceException(
        sourceId: id,
        message: 'MangaDex chapters failed: ${_errorMessage(error)}',
        cause: error,
      );
    } catch (error) {
      if (error is MangaSourceException) rethrow;

      throw MangaSourceException(
        sourceId: id,
        message: 'Could not read MangaDex chapters.',
        cause: error,
      );
    }
  }

  MangaChapter? _parseChapter(
    Map<String, dynamic> item,
    String mangaId,
  ) {
    final chapterId = item['id'];
    final attributes = item['attributes'];

    if (chapterId is! String ||
        attributes is! Map<String, dynamic>) {
      return null;
    }

    final rawNumber = attributes['chapter'];
    final number = rawNumber is String
        ? double.tryParse(rawNumber)
        : rawNumber is num
            ? rawNumber.toDouble()
            : null;

    if (number == null) return null;

    final rawTitle = attributes['title'];
    final chapterTitle = rawTitle is String
        ? rawTitle.trim()
        : '';

    final title = chapterTitle.isEmpty
        ? 'Chapter $number'
        : 'Chapter $number - $chapterTitle';

    return MangaChapter(
      id: chapterId,
      mangaSourceId: mangaId,
      title: title,
      chapterNumber: number,
    );
  }

  @override
  Future<List<MangaPage>> getPages(
    MangaChapter chapter,
  ) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/at-home/server/${chapter.id}',
      );

      final body = response.data;
      if (body == null) {
        throw StateError('MangaDex returned an empty response.');
      }

      final baseUrl = body['baseUrl'];
      final chapterData = body['chapter'];

      if (baseUrl is! String ||
          chapterData is! Map<String, dynamic>) {
        throw StateError('Invalid MangaDex reader response.');
      }

      final hash = chapterData['hash'];
      final dataSaver = chapterData['dataSaver'];
      final data = chapterData['data'];
      final useDataSaver = dataSaver is List && dataSaver.isNotEmpty;
      final filenames = useDataSaver ? dataSaver : data;
      final imageQualityPath = useDataSaver ? 'data-saver' : 'data';

      if (hash is! String ||
          filenames is! List ||
          filenames.isEmpty) {
        throw StateError('No reader pages were returned.');
      }

      final baseUri = Uri.tryParse(baseUrl);

      if (baseUri == null ||
          baseUri.scheme != 'https' ||
          !_isAllowedReaderHost(baseUri.host)) {
        throw StateError('MangaDex returned an untrusted reader host.');
      }

      final pages = <MangaPage>[];

      for (var index = 0; index < filenames.length; index++) {
        final filename = filenames[index];
        if (filename is! String || filename.isEmpty) continue;

        final pageUri = baseUri.resolve(
          '/$imageQualityPath/${Uri.encodeComponent(hash)}/'
          '${Uri.encodeComponent(filename)}',
        );

        if (!_isAllowedReaderHost(pageUri.host) ||
            pageUri.scheme != 'https') {
          continue;
        }

        pages.add(
          MangaPage(
            pageNumber: index + 1,
            imageUrl: pageUri.toString(),
          ),
        );
      }

      if (pages.isEmpty) {
        throw StateError('No valid reader page URLs were returned.');
      }

      return pages;
    } on DioException catch (error) {
      throw MangaSourceException(
        sourceId: id,
        message: 'MangaDex reader failed: ${_errorMessage(error)}',
        cause: error,
      );
    } catch (error) {
      throw MangaSourceException(
        sourceId: id,
        message: 'Could not load MangaDex reader pages.',
        cause: error,
      );
    }
  }

  bool _isAllowedReaderHost(String host) {
    final value = host.toLowerCase();

    return value == 'mangadex.network' ||
        value.endsWith('.mangadex.network');
  }

  String _errorMessage(DioException error) {
    final status = error.response?.statusCode;

    if (status == 429) {
      return 'Too many requests. Please wait and try again.';
    }

    if (status != null) {
      return 'Server returned HTTP $status.';
    }

    return 'Check your internet connection and try again.';
  }
}

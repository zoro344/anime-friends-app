import '../../../domain/models/manga_source_models.dart';

class MangaFireResponseParser {
  const MangaFireResponseParser();

  List<MangaSearchResult> parseSearch(Object? payload) {
    final root = _map(payload);
    final items = _list(root?['results'] ?? root?['data'] ?? root?['items']);
    final output = <MangaSearchResult>[];

    for (final item in items) {
      final map = _map(item);
      if (map == null || !_isSafe(map)) continue;

      final id = _string(
        map['id'] ?? map['hid'] ?? map['slug'] ?? map['mangaId'],
      );
      final title = _string(map['title'] ?? map['name']);
      if (id.isEmpty || title.isEmpty) continue;

      final cover = _httpsUrl(
        map['cover'] ??
            map['image'] ??
            map['img'] ??
            map['poster'] ??
            map['thumbnail'],
      );

      output.add(
        MangaSearchResult(
          sourceId: 'mangafire',
          id: id,
          title: title,
          coverUrl: cover,
          description: _string(
            map['synopsis'] ?? map['description'] ?? map['alt'],
          ),
          status: _string(map['status']),
        ),
      );
    }

    return output;
  }

  List<MangaChapter> parseChapters(
    Object? payload, {
    required String mangaSourceId,
  }) {
    final root = _map(payload);
    final items = payload is List
        ? payload.cast<Object?>()
        : _list(
            root?['chapters'] ??
                root?['results'] ??
                root?['items'] ??
                root?['data'],
          );

    final output = <MangaChapter>[];

    for (final item in items) {
      final map = _map(item);
      if (map == null) continue;

      final id = _string(
        map['chapterId'] ?? map['id'] ?? map['chapter_id'],
      );
      final number = _number(
        map['number'] ?? map['chapter'] ?? map['chapterNumber'],
      );
      if (id.isEmpty || number == null) continue;

      final title = _string(map['title'] ?? map['name']);

      output.add(
        MangaChapter(
          id: id,
          mangaSourceId: mangaSourceId,
          title: title.isEmpty ? 'Chapter ${_format(number)}' : title,
          chapterNumber: number,
        ),
      );
    }

    return output;
  }

  List<MangaPage> parsePages(Object? payload) {
    final root = _map(payload);
    final items = payload is List
        ? payload.cast<Object?>()
        : _list(
            root?['pages'] ??
                root?['images'] ??
                root?['results'] ??
                root?['data'],
          );

    final output = <MangaPage>[];

    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      final map = _map(item);
      final url = _httpsUrl(
        item is String
            ? item
            : map?['url'] ?? map?['image'] ?? map?['src'],
      );
      if (url == null) continue;

      output.add(
        MangaPage(
          pageNumber: index + 1,
          imageUrl: url,
        ),
      );
    }

    return output;
  }

  bool _isSafe(Map<String, dynamic> map) {
    final rating = _string(
      map['contentRating'] ?? map['content_rating'] ?? map['rating'],
    ).toLowerCase();

    if (const {
      'adult',
      'mature',
      'explicit',
      'nsfw',
      'erotica',
      'pornographic',
      'hentai',
      'smut',
    }.contains(rating)) {
      return false;
    }

    if (map['isAdult'] == true ||
        map['is_adult'] == true ||
        map['nsfw'] == true) {
      return false;
    }

    final tags = [
      ..._list(map['genres']),
      ..._list(map['tags']),
    ].map((value) => _string(value).toLowerCase());

    const blocked = {
      'adult',
      'erotica',
      'pornographic',
      'hentai',
      'smut',
    };

    return !tags.any((tag) => blocked.contains(tag));
  }

  Map<String, dynamic>? _map(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map(
        (key, value) => MapEntry(key.toString(), value),
      );
    }
    return null;
  }

  List<Object?> _list(Object? value) =>
      value is List ? value.cast<Object?>() : const [];

  String _string(Object? value) =>
      value == null ? '' : value.toString().trim();

  double? _number(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(_string(value));
  }

  String? _httpsUrl(Object? value) {
    final text = _string(value);
    final uri = Uri.tryParse(text);

    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }

    return uri.toString();
  }

  String _format(double value) =>
      value == value.roundToDouble()
          ? value.toInt().toString()
          : value.toString();
}

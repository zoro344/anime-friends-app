class MangaSearchResult {
  final String sourceId;
  final String id;
  final String title;
  final String? coverUrl;
  final String description;
  final String status;

  const MangaSearchResult({
    required this.sourceId,
    required this.id,
    required this.title,
    required this.coverUrl,
    required this.description,
    required this.status,
  });
}

class MangaChapter {
  final String id;
  final String mangaSourceId;
  final String title;
  final double chapterNumber;

  /// The source's actual chapter webpage URL, when available.
  /// MangaDex can continue using its native reader without this field.
  final String? readerUrl;

  const MangaChapter({
    required this.id,
    required this.mangaSourceId,
    required this.title,
    required this.chapterNumber,
    this.readerUrl,
  });
}

class MangaPage {
  final int pageNumber;
  final String imageUrl;
  final Map<String, String> headers;

  MangaPage({
    required this.pageNumber,
    required this.imageUrl,
    Map<String, String> headers = const {},
  }) : headers = Map.unmodifiable(headers) {
    final uri = Uri.tryParse(imageUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw ArgumentError('Manga page URL must use HTTPS.');
    }
  }
}

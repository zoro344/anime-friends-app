import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/anime_source.dart';
import '../../domain/models/anime_source_models.dart';

/// A restricted JSON API adapter.
///
/// The API must use HTTPS and return the JSON structures documented below.
/// It does not download, install, or execute extension packages.
class JsonApiAnimeSource implements AnimeSource {
  JsonApiAnimeSource({
    required this.id,
    required this.name,
    required this.baseUrl,
    http.Client? client,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null {
    if (baseUrl.scheme != 'https' ||
        baseUrl.host.isEmpty ||
        baseUrl.userInfo.isNotEmpty) {
      throw ArgumentError('Source URL must use HTTPS.');
    }
  }

  @override
  final String id;

  @override
  final String name;

  @override
  String get version => '1.0.0';

  final Uri baseUrl;
  final http.Client _client;
  final bool _ownsClient;

  static const int _maxResponseBytes = 1024 * 1024;

  Uri _endpoint(List<String> segments, [Map<String, String>? query]) {
    final uri = baseUrl.replace(
      pathSegments: [
        ...baseUrl.pathSegments.where((part) => part.isNotEmpty),
        ...segments,
      ],
      queryParameters: query,
    );

    if (uri.scheme != 'https' || uri.host != baseUrl.host) {
      throw const FormatException('Invalid source endpoint.');
    }

    return uri;
  }

  Future<dynamic> _getJson(Uri uri) async {
    if (uri.scheme != 'https' || uri.host != baseUrl.host) {
      throw const FormatException('Request URL is not allowed.');
    }

    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers['Accept'] = 'application/json';

    final response = await _client.send(request).timeout(
      const Duration(seconds: 20),
    );

    if (response.statusCode != 200) {
      throw Exception('Source request failed: HTTP ${response.statusCode}');
    }

    if (response.request?.url.host != baseUrl.host ||
        response.request?.url.scheme != 'https') {
      throw const FormatException('Unexpected response host.');
    }

    if (response.contentLength != null &&
        response.contentLength! > _maxResponseBytes) {
      throw const FormatException('Source response is too large.');
    }

    final bytes = <int>[];

    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 20),
    )) {
      if (bytes.length + chunk.length > _maxResponseBytes) {
        throw const FormatException('Source response is too large.');
      }
      bytes.addAll(chunk);
    }

    return jsonDecode(utf8.decode(bytes));
  }

  Map<String, dynamic> _map(dynamic value) {
    if (value is! Map) {
      throw const FormatException('Expected a JSON object.');
    }
    return Map<String, dynamic>.from(value);
  }

  List<dynamic> _list(dynamic value) {
    if (value is List) return value;
    if (value is Map && value['results'] is List) {
      return value['results'] as List;
    }
    throw const FormatException('Expected a JSON list.');
  }

  String _requiredString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Missing or invalid $key.');
    }
    return value.trim();
  }

  String? _optionalString(Map<String, dynamic> json, String key) {
    final value = json[key];
    return value is String && value.trim().isNotEmpty
        ? value.trim()
        : null;
  }

  Uri _safeMediaUri(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('Media URL must use HTTPS.');
    }
    return uri;
  }

  @override
  Future<List<SourceAnime>> searchAnime(String query) async {
    if (query.trim().isEmpty) return [];

    final data = await _getJson(
      _endpoint(['search'], {'q': query.trim()}),
    );

    return _list(data).map((item) {
      final json = _map(item);
      return SourceAnime(
        sourceId: _requiredString(json, 'id'),
        title: _requiredString(json, 'title'),
        imageUrl: _optionalString(json, 'image'),
        description: _optionalString(json, 'description'),
      );
    }).toList(growable: false);
  }

  @override
  Future<SourceAnimeDetails?> getAnimeDetails(String animeSourceId) async {
    final data = await _getJson(
      _endpoint(['anime', animeSourceId]),
    );

    final json = _map(data);

    return SourceAnimeDetails(
      sourceId: _requiredString(json, 'id'),
      title: _requiredString(json, 'title'),
      imageUrl: _optionalString(json, 'image'),
      description: _optionalString(json, 'description'),
      status: _optionalString(json, 'status'),
      genres: _optionalString(json, 'genres'),
      episodeCount: json['episodeCount'] is int
          ? json['episodeCount'] as int
          : null,
    );
  }

  @override
  Future<List<SourceEpisode>> getEpisodes(String animeSourceId) async {
    final data = await _getJson(
      _endpoint(['anime', animeSourceId, 'episodes']),
    );

    return _list(data).map((item) {
      final json = _map(item);
      final number = json['number'];

      if (number is! num) {
        throw const FormatException('Invalid episode number.');
      }

      return SourceEpisode(
        sourceEpisodeId: _requiredString(json, 'id'),
        animeSourceId: animeSourceId,
        title: _optionalString(json, 'title') ?? 'Episode ${number.toInt()}',
        episodeNumber: number.toInt(),
        thumbnailUrl: _optionalString(json, 'thumbnail'),
      );
    }).toList(growable: false);
  }

  @override
  Future<ResolvedAnimeEpisode> resolveEpisode(
    SourceEpisode episode,
  ) async {
    final data = await _getJson(
      _endpoint(['episodes', episode.sourceEpisodeId, 'streams']),
    );

    final json = _map(data);
    final rawVideos = json['videos'];
    final rawSubtitles = json['subtitles'];

    if (rawVideos is! List || rawVideos.isEmpty) {
      throw const FormatException('No playable video variants returned.');
    }

    final videos = rawVideos.map((item) {
      final video = _map(item);
      final url = _safeMediaUri(
        _requiredString(video, 'url'),
      );

      final rawType = _optionalString(video, 'type')?.toLowerCase();

      final type = switch (rawType) {
        'hls' => AnimeStreamType.hls,
        'dash' => AnimeStreamType.dash,
        'mp4' => AnimeStreamType.mp4,
        _ => AnimeStreamType.unknown,
      };

      // Only explicitly supported stream types are passed to the player.
      if (type == AnimeStreamType.unknown ||
          type == AnimeStreamType.dash) {
        throw const FormatException(
          'This stream format is not supported by this adapter.',
        );
      }

      return AnimeVideoVariant(
        id: _requiredString(video, 'id'),
        url: url.toString(),
        quality: _optionalString(video, 'quality') ?? 'Auto',
        type: type,
      );
    }).toList(growable: false);

    final subtitles = <AnimeSubtitleTrack>[];

    if (rawSubtitles is List) {
      for (final item in rawSubtitles) {
        final subtitle = _map(item);
        final uri = _safeMediaUri(
          _requiredString(subtitle, 'url'),
        );

        subtitles.add(
          AnimeSubtitleTrack(
            id: _requiredString(subtitle, 'id'),
            language: _optionalString(subtitle, 'language') ?? 'Unknown',
            label: _optionalString(subtitle, 'label') ?? 'Subtitle',
            url: uri.toString(),
            isDefault: subtitle['default'] == true,
          ),
        );
      }
    }

    return ResolvedAnimeEpisode(
      episode: episode,
      videos: videos,
      subtitles: subtitles,
    );
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

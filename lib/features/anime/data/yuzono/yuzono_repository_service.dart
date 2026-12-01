import 'dart:convert';

import 'package:http/http.dart' as http;

/// Metadata from Yuzono's Aniyomi-compatible repository index.
/// APK metadata is displayed only; this class does not install or execute APKs.
class YuzonoExtensionEntry {
  const YuzonoExtensionEntry({
    required this.name,
    required this.packageName,
    required this.apk,
    required this.language,
    required this.code,
    required this.version,
    required this.isNsfw,
    required this.isTorrent,
    required this.sources,
  });

  final String name;
  final String packageName;
  final String apk;
  final String language;
  final int code;
  final String version;
  final bool isNsfw;
  final bool isTorrent;
  final List<YuzonoSourceEntry> sources;

  factory YuzonoExtensionEntry.fromJson(Map<String, dynamic> json) {
    String requiredString(String key, {int max = 180}) {
      final value = json[key];
      if (value is! String ||
          value.trim().isEmpty ||
          value.trim().length > max) {
        throw FormatException('Invalid Yuzono field: $key');
      }
      return value.trim();
    }

    final code = json['code'];
    final rawSources = json['sources'];

    if (code is! int ||
        code < 0 ||
        rawSources is! List ||
        rawSources.length > 100) {
      throw const FormatException('Invalid Yuzono extension metadata.');
    }

    final sources = <YuzonoSourceEntry>[];

    for (final item in rawSources) {
      if (item is! Map) {
        throw const FormatException('Invalid Yuzono source entry.');
      }

      sources.add(
        YuzonoSourceEntry.fromJson(Map<String, dynamic>.from(item)),
      );
    }

    return YuzonoExtensionEntry(
      name: requiredString('name'),
      packageName: requiredString('pkg'),
      apk: requiredString('apk', max: 240),
      language: requiredString('lang', max: 12),
      code: code,
      version: requiredString('version', max: 40),
      isNsfw: json['nsfw'] is! int || json['nsfw'] != 0,
      isTorrent: json['torrent'] == 1,
      sources: List.unmodifiable(sources),
    );
  }
}

class YuzonoSourceEntry {
  const YuzonoSourceEntry({
    required this.name,
    required this.language,
    required this.id,
    required this.baseUrl,
  });

  final String name;
  final String language;
  final String id;
  final Uri baseUrl;

  factory YuzonoSourceEntry.fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    final language = json['lang'];
    final id = json['id'];
    final rawUrl = json['baseUrl'];

    if (name is! String ||
        name.trim().isEmpty ||
        language is! String ||
        language.trim().isEmpty ||
        id is! String ||
        id.trim().isEmpty ||
        rawUrl is! String) {
      throw const FormatException('Invalid Yuzono source fields.');
    }

    final uri = Uri.tryParse(rawUrl);

    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('Yuzono source URL must use HTTPS.');
    }

    return YuzonoSourceEntry(
      name: name.trim(),
      language: language.trim(),
      id: id.trim(),
      baseUrl: uri,
    );
  }
}

class YuzonoRepositoryException implements Exception {
  const YuzonoRepositoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Yuzono has its own index format, so it must not use the generic
/// Anime Friends extension-manifest parser.
class YuzonoRepositoryService {
  YuzonoRepositoryService({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  static final Uri indexUri = Uri.parse(
    'https://raw.githubusercontent.com/yuzono/anime-repo/repo/index.min.json',
  );

  static const int _maxBytes = 3 * 1024 * 1024;

  final http.Client _client;
  final bool _ownsClient;

  Future<List<YuzonoExtensionEntry>> fetchIndex() async {
    try {
      final request = http.Request('GET', indexUri)
        ..headers['Accept'] = 'application/json';

      final response = await _client.send(request).timeout(
        const Duration(seconds: 25),
      );

      if (response.statusCode != 200) {
        throw YuzonoRepositoryException(
          'Yuzono index request failed (${response.statusCode}).',
        );
      }

      if (response.request?.url.scheme != 'https') {
        throw const YuzonoRepositoryException(
          'Yuzono index redirected away from HTTPS.',
        );
      }

      if (response.contentLength != null &&
          response.contentLength! > _maxBytes) {
        throw const YuzonoRepositoryException(
          'Yuzono index is too large.',
        );
      }

      final bytes = <int>[];

      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 25),
      )) {
        if (bytes.length + chunk.length > _maxBytes) {
          throw const YuzonoRepositoryException(
            'Yuzono index is too large.',
          );
        }

        bytes.addAll(chunk);
      }

      final decoded = jsonDecode(utf8.decode(bytes));

      if (decoded is! List || decoded.length > 2000) {
        throw const YuzonoRepositoryException(
          'Yuzono returned an unsupported index format.',
        );
      }

      final entries = <YuzonoExtensionEntry>[];
      final packageNames = <String>{};

      for (final item in decoded) {
        if (item is! Map) continue;

        try {
          final entry = YuzonoExtensionEntry.fromJson(
            Map<String, dynamic>.from(item),
          );

          if (!entry.isNsfw && packageNames.add(entry.packageName)) {
            entries.add(entry);
          }
        } on FormatException {
          // Ignore malformed records without losing valid records.
        }
      }

      return List.unmodifiable(entries);
    } on YuzonoRepositoryException {
      rethrow;
    } on FormatException {
      throw const YuzonoRepositoryException(
        'Yuzono index contains invalid JSON.',
      );
    } catch (_) {
      throw const YuzonoRepositoryException(
        'Could not load Yuzono. Check your connection and retry.',
      );
    }
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'mangayomi_js_source.dart';

class InstalledMangaYomiSource {
  const InstalledMangaYomiSource({
    required this.id,
    required this.name,
    required this.version,
    required this.baseUrl,
    required this.scriptUrl,
    required this.sourceCode,
  });

  final String id;
  final String name;
  final String version;
  final String baseUrl;
  final String scriptUrl;
  final String sourceCode;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'version': version,
        'baseUrl': baseUrl,
        'scriptUrl': scriptUrl,
        'sourceCode': sourceCode,
      };

  factory InstalledMangaYomiSource.fromJson(Map<String, dynamic> json) {
    return InstalledMangaYomiSource(
      id: json['id'] as String,
      name: json['name'] as String,
      version: json['version'] as String? ?? 'Unknown',
      baseUrl: json['baseUrl'] as String,
      scriptUrl: json['scriptUrl'] as String,
      sourceCode: json['sourceCode'] as String,
    );
  }

  MangaYomiJsSource createRuntime() => MangaYomiJsSource(
        id: id,
        name: name,
        version: version,
        baseUrl: baseUrl,
        sourceCode: sourceCode,
      );
}

class MangaYomiSourceManager {
  MangaYomiSourceManager({
    FlutterSecureStorage? storage,
    http.Client? client,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _client = client ?? http.Client(),
        _ownsClient = client == null;

  static const String _storageKey = 'anime_friends_mangayomi_sources_v1';
  static const int _maxScriptBytes = 2 * 1024 * 1024;

  final FlutterSecureStorage _storage;
  final http.Client _client;
  final bool _ownsClient;

  Uri _validateUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.host == 'localhost' ||
        uri.host.endsWith('.local')) {
      throw const FormatException('A public HTTPS URL is required.');
    }
    return uri;
  }

  Future<List<InstalledMangaYomiSource>> getSources() async {
    final raw = await _storage.read(key: _storageKey);
    if (raw == null || raw.isEmpty) return [];

    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      throw const FormatException('Saved manga source list is invalid.');
    }

    final sources = <InstalledMangaYomiSource>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      try {
        sources.add(
          InstalledMangaYomiSource.fromJson(
            Map<String, dynamic>.from(item),
          ),
        );
      } catch (_) {
        // Ignore malformed entries without losing valid installed sources.
      }
    }
    return sources;
  }

  Future<InstalledMangaYomiSource> addSource({
    required String name,
    required String scriptUrl,
    required String baseUrl,
    String version = 'Unknown',
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const FormatException('Source name cannot be empty.');
    }

    final scriptUri = _validateUrl(scriptUrl);
    final baseUri = _validateUrl(baseUrl);

    final response = await _client.get(
      scriptUri,
      headers: const {'Accept': 'text/javascript, application/javascript, */*'},
    ).timeout(const Duration(seconds: 25));

    final finalUri = response.request?.url;
    if (finalUri == null) {
      throw const FormatException('Missing final script URL.');
    }
    _validateUrl(finalUri.toString());

    if (response.statusCode != 200) {
      throw FormatException('Script download failed (${response.statusCode}).');
    }
    if (response.bodyBytes.length > _maxScriptBytes) {
      throw const FormatException('Extension script exceeds the 2 MB limit.');
    }

    final script = utf8.decode(response.bodyBytes);
    if (script.trim().isEmpty ||
        !script.contains('DefaultExtension')) {
      throw const FormatException(
        'This does not look like a MangaYomi extension script.',
      );
    }

    final id = base64Url
        .encode(utf8.encode(finalUri.toString()))
        .replaceAll('=', '');

    final installed = InstalledMangaYomiSource(
      id: id,
      name: cleanName,
      version: version.trim().isEmpty ? 'Unknown' : version.trim(),
      baseUrl: baseUri.toString(),
      scriptUrl: finalUri.toString(),
      sourceCode: script,
    );

    final sources = await getSources();
    if (sources.any((source) => source.id == id)) {
      throw const FormatException('This manga source is already installed.');
    }

    sources.add(installed);
    await _storage.write(
      key: _storageKey,
      value: jsonEncode(sources.map((source) => source.toJson()).toList()),
    );
    return installed;
  }

  Future<void> removeSource(String id) async {
    final sources = await getSources();
    sources.removeWhere((source) => source.id == id);
    await _storage.write(
      key: _storageKey,
      value: jsonEncode(sources.map((source) => source.toJson()).toList()),
    );
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../domain/models/extension_manifest.dart';

class ExtensionRepositoryException implements Exception {
  const ExtensionRepositoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ExtensionRepositoryService {
  ExtensionRepositoryService({
    http.Client? httpClient,
    FlutterSecureStorage? storage,
  })  : _client = httpClient ?? http.Client(),
        _ownsClient = httpClient == null,
        _storage = storage ?? const FlutterSecureStorage();

  static const String _repositoriesKey =
      'anime_friends_extension_repositories';

  static const String _installedKey =
      'anime_friends_installed_extensions';

  static const int _maxManifestBytes = 1024 * 1024;

  final http.Client _client;
  final bool _ownsClient;
  final FlutterSecureStorage _storage;

  Future<List<String>> getRepositoryUrls() async {
    return _readStringList(_repositoriesKey);
  }

  Future<List<String>> getInstalledExtensionIds() async {
    return _readStringList(_installedKey);
  }

  Future<ExtensionRepositoryManifest> previewRepository(
    String rawUrl,
  ) async {
    final uri = _validateRepositoryUrl(rawUrl);
    return _fetchManifest(uri);
  }

  Future<void> addRepository(String rawUrl) async {
    final uri = _validateRepositoryUrl(rawUrl);
    final urls = await getRepositoryUrls();

    if (urls.contains(uri.toString())) {
      throw const ExtensionRepositoryException(
        'This repository has already been added.',
      );
    }

    // Validate the remote manifest before saving the repository.
    await _fetchManifest(uri);

    urls.add(uri.toString());

    await _storage.write(
      key: _repositoriesKey,
      value: jsonEncode(urls),
    );
  }

  Future<ExtensionRepositoryManifest> refreshRepository(
    String rawUrl,
  ) async {
    final uri = _validateRepositoryUrl(rawUrl);
    final urls = await getRepositoryUrls();

    if (!urls.contains(uri.toString())) {
      throw const ExtensionRepositoryException(
        'Repository has not been added.',
      );
    }

    return _fetchManifest(uri);
  }

  Future<void> removeRepository(String rawUrl) async {
    final uri = _validateRepositoryUrl(rawUrl);
    final urls = await getRepositoryUrls();

    urls.remove(uri.toString());

    await _storage.write(
      key: _repositoriesKey,
      value: jsonEncode(urls),
    );
  }

  Future<void> setExtensionInstalled(
    String extensionId, {
    required bool installed,
  }) async {
    if (!RegExp(r'^[a-z0-9][a-z0-9._-]{2,63}$')
        .hasMatch(extensionId)) {
      throw const ExtensionRepositoryException(
        'Invalid extension ID.',
      );
    }

    final ids = await getInstalledExtensionIds();

    if (installed) {
      if (!ids.contains(extensionId)) {
        ids.add(extensionId);
      }
    } else {
      ids.remove(extensionId);
    }

    await _storage.write(
      key: _installedKey,
      value: jsonEncode(ids),
    );
  }

  Uri _validateRepositoryUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());

    if (uri == null ||
        uri.scheme != 'https' ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const ExtensionRepositoryException(
        'Enter a valid public HTTPS repository manifest URL.',
      );
    }

    return uri;
  }

  Future<ExtensionRepositoryManifest> _fetchManifest(
    Uri uri,
  ) async {
    try {
      final request = http.Request('GET', uri)
        ..headers['Accept'] = 'application/json';

      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 20));

      if (response.request != null &&
          response.request!.url.scheme != 'https') {
        throw const ExtensionRepositoryException(
          'Repository redirected to a non-HTTPS address.',
        );
      }

      if (response.statusCode != 200) {
        throw ExtensionRepositoryException(
          'Repository request failed (${response.statusCode}).',
        );
      }

      if (response.contentLength != null &&
          response.contentLength! > _maxManifestBytes) {
        throw const ExtensionRepositoryException(
          'Repository manifest is too large.',
        );
      }

      final bytes = <int>[];

      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 20),
      )) {
        if (bytes.length + chunk.length > _maxManifestBytes) {
          throw const ExtensionRepositoryException(
            'Repository manifest is too large.',
          );
        }
        bytes.addAll(chunk);
      }

      final body = utf8.decode(bytes);
      final decoded = jsonDecode(body);

      if (decoded is! Map<String, dynamic>) {
        throw const ExtensionRepositoryException(
          'Repository returned an invalid JSON document.',
        );
      }

      return ExtensionRepositoryManifest.fromJson(decoded);
    } on ExtensionRepositoryException {
      rethrow;
    } on FormatException {
      throw const ExtensionRepositoryException(
        'Repository manifest contains invalid JSON or fields.',
      );
    } catch (_) {
      throw const ExtensionRepositoryException(
        'Could not load the repository. Check the URL and connection.',
      );
    }
  }

  Future<List<String>> _readStringList(String key) async {
    final raw = await _storage.read(key: key);

    if (raw == null || raw.isEmpty) return [];

    try {
      final decoded = jsonDecode(raw);

      if (decoded is! List ||
          decoded.any((item) => item is! String)) {
        throw const FormatException();
      }

      return decoded.cast<String>();
    } catch (_) {
      throw const ExtensionRepositoryException(
        'Saved extension data is invalid.',
      );
    }
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

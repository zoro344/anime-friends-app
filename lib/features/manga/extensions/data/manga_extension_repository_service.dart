import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../domain/manga_extension_manifest.dart';

class MangaExtensionRepository {
  const MangaExtensionRepository({
    required this.name,
    required this.indexUrl,
  });

  final String name;
  final Uri indexUrl;

  factory MangaExtensionRepository.fromUrl(String value) {
    final uri = Uri.tryParse(value.trim());

    if (uri == null || !isPublicHttpsUri(uri)) {
      throw const FormatException(
        'Repository URL must be a public HTTPS URL.',
      );
    }

    return MangaExtensionRepository(
      name: uri.host,
      indexUrl: uri,
    );
  }
}

class MangaExtensionRepositoryResult {
  const MangaExtensionRepositoryResult({
    required this.repository,
    required this.extensions,
    required this.errors,
  });

  final MangaExtensionRepository repository;
  final List<MangaExtensionManifest> extensions;
  final List<String> errors;
}

class MangaExtensionRepositoryService {
  MangaExtensionRepositoryService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  static const _maximumIndexBytes = 1024 * 1024;
  static const _requestTimeout = Duration(seconds: 20);

  static const _allowedExtensionIds = <String>{
    'mangafire',
    'comix',
  };

  Future<MangaExtensionRepositoryResult> fetch(
    MangaExtensionRepository repository,
  ) async {
    final request = http.Request('GET', repository.indexUrl)
      ..headers['accept'] = 'application/json';

    final response = await _client
        .send(request)
        .timeout(_requestTimeout);

    if (response.statusCode != 200) {
      await response.stream.drain<void>();
      throw Exception(
        'Repository request failed with HTTP ${response.statusCode}.',
      );
    }

    final contentLength = response.contentLength;
    if (contentLength != null && contentLength > _maximumIndexBytes) {
      await response.stream.drain<void>();
      throw const FormatException('Repository index is too large.');
    }

    final bytes = await _readBoundedResponse(response);
    final decoded = jsonDecode(utf8.decode(bytes));

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid repository index.');
    }

    if (decoded['formatVersion'] != 1) {
      throw const FormatException(
        'Unsupported repository index format.',
      );
    }

    final rawExtensions = decoded['extensions'];
    if (rawExtensions is! List) {
      throw const FormatException(
        'Repository index has no extension list.',
      );
    }

    final extensions = <MangaExtensionManifest>[];
    final errors = <String>[];
    final seenIds = <String>{};

    for (var index = 0; index < rawExtensions.length; index++) {
      try {
        final raw = rawExtensions[index];

        if (raw is! Map) {
          throw const FormatException('Entry must be an object.');
        }

        final manifest = MangaExtensionManifest.fromJson(
          Map<String, dynamic>.from(raw),
          repositoryUri: repository.indexUrl,
        );

        if (!_allowedExtensionIds.contains(manifest.id)) {
          throw FormatException(
            'Unsupported extension ID: ${manifest.id}',
          );
        }

        if (!seenIds.add(manifest.id)) {
          throw FormatException(
            'Duplicate extension ID: ${manifest.id}',
          );
        }

        extensions.add(manifest);
      } catch (error) {
        errors.add('Entry ${index + 1}: $error');
      }
    }

    return MangaExtensionRepositoryResult(
      repository: repository,
      extensions: List.unmodifiable(extensions),
      errors: List.unmodifiable(errors),
    );
  }

  Future<List<int>> _readBoundedResponse(
    http.StreamedResponse response,
  ) async {
    final builder = BytesBuilder(copy: false);
    var totalBytes = 0;

    await for (final chunk in response.stream.timeout(_requestTimeout)) {
      totalBytes += chunk.length;

      if (totalBytes > _maximumIndexBytes) {
        throw const FormatException('Repository index is too large.');
      }

      builder.add(chunk);
    }

    return builder.takeBytes();
  }

  void dispose() {
    _client.close();
  }
}

import 'dart:convert';

import '../../domain/manga_extension_manifest.dart';

enum MangayomiMangaCodeLanguage {
  dart,
  javascript,
}

class MangayomiMangaCatalogueEntry {
  const MangayomiMangaCatalogueEntry({
    required this.repository,
    required this.id,
    required this.key,
    required this.name,
    required this.baseUrl,
    required this.sourceCodeUrl,
    required this.version,
    required this.codeLanguage,
    required this.language,
    this.iconUrl,
    this.apiUrl,
    this.isNsfw = false,
    this.hasCloudflare = false,
    this.isFullData = false,
    this.dateFormat,
    this.dateFormatLocale,
    this.additionalParams,
    this.notes,
    this.minimumAppVersion,
  });

  final Uri repository;
  final int id;
  final String key;
  final String name;
  final Uri baseUrl;
  final Uri sourceCodeUrl;
  final String version;
  final MangayomiMangaCodeLanguage codeLanguage;
  final String language;
  final Uri? iconUrl;
  final Uri? apiUrl;
  final bool isNsfw;
  final bool hasCloudflare;
  final bool isFullData;
  final String? dateFormat;
  final String? dateFormatLocale;
  final String? additionalParams;
  final String? notes;
  final String? minimumAppVersion;

  factory MangayomiMangaCatalogueEntry.fromJson(
    Map<String, dynamic> json, {
    required Uri repositoryUri,
  }) {
    String requiredText(String field) {
      final value = json[field];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Missing or invalid $field.');
      }
      return value.trim();
    }

    Uri checkedUrl(
      String value,
      String field, {
      bool httpsOnly = false,
    }) {
      final uri = repositoryUri.resolve(value.trim());

      final validScheme = httpsOnly
          ? uri.scheme == 'https'
          : uri.scheme == 'https' || uri.scheme == 'http';

      final publicUri = uri.scheme == 'https'
          ? isPublicHttpsUri(uri)
          : isPublicHttpsUri(uri.replace(scheme: 'https'));

      if (!validScheme ||
          !publicUri ||
          uri.hasFragment ||
          (uri.hasPort && uri.port != (uri.scheme == 'https' ? 443 : 80))) {
        throw FormatException('Invalid or unsafe $field URL.');
      }

      return uri;
    }

    if (!isPublicHttpsUri(repositoryUri) ||
        repositoryUri.hasQuery ||
        repositoryUri.hasFragment) {
      throw const FormatException('Invalid repository URL.');
    }

    final rawId = json['id'];
    final rawType = json['itemType'];
    final rawLanguage = json['sourceCodeLanguage'];

    if (rawId is! int ||
        rawId == 0 ||
        rawType != 0 ||
        rawLanguage is! int ||
        rawLanguage < 0 ||
        rawLanguage > 1) {
      throw const FormatException(
        'Invalid manga source ID, content type, or code language.',
      );
    }

    final version = requiredText('version');
    if (!RegExp(r'^\d+\.\d+\.\d+(?:[-+][a-zA-Z0-9.-]+)?$')
        .hasMatch(version)) {
      throw const FormatException('Invalid source version.');
    }

    final repositoryIdentity = repositoryUri.resolve('.').toString();
    final key =
        'manga:$repositoryIdentity:${rawLanguage.toString()}:$rawId';

    Uri? optionalUrl(String field, {bool httpsOnly = false}) {
      final value = json[field];
      if (value == null || value == '') return null;
      if (value is! String) {
        throw FormatException('Invalid $field.');
      }
      return checkedUrl(value, field, httpsOnly: httpsOnly);
    }

    String? optionalText(String field) {
      final value = json[field];
      if (value == null) return null;
      if (value is! String) {
        throw FormatException('Invalid $field.');
      }
      return value;
    }

    return MangayomiMangaCatalogueEntry(
      repository: repositoryUri,
      id: rawId,
      key: key,
      name: requiredText('name'),
      baseUrl: checkedUrl(requiredText('baseUrl'), 'base'),
      sourceCodeUrl: checkedUrl(
        requiredText('sourceCodeUrl'),
        'source code',
        httpsOnly: true,
      ),
      version: version,
      codeLanguage: MangayomiMangaCodeLanguage.values[rawLanguage],
      language: requiredText('lang'),
      iconUrl: optionalUrl('iconUrl'),
      apiUrl: optionalUrl('apiUrl', httpsOnly: true),
      isNsfw: json['isNsfw'] == true,
      hasCloudflare: json['hasCloudflare'] == true,
      isFullData: json['isFullData'] == true,
      dateFormat: optionalText('dateFormat'),
      dateFormatLocale: optionalText('dateFormatLocale'),
      additionalParams: optionalText('additionalParams'),
      notes: optionalText('notes'),
      minimumAppVersion: optionalText('appMinVerReq'),
    );
  }

  Map<String, Object?> toManifest() => {
        'id': id,
        'name': name,
        'baseUrl': baseUrl.toString(),
        'sourceCodeUrl': sourceCodeUrl.toString(),
        'version': version,
        'itemType': 0,
        'sourceCodeLanguage': codeLanguage.index,
        'lang': language,
        'iconUrl': iconUrl?.toString() ?? '',
        'apiUrl': apiUrl?.toString() ?? '',
        'isNsfw': isNsfw,
        'hasCloudflare': hasCloudflare,
        'isFullData': isFullData,
        'dateFormat': dateFormat,
        'dateFormatLocale': dateFormatLocale,
        'additionalParams': additionalParams,
        'notes': notes,
        'appMinVerReq': minimumAppVersion,
      };
}

class MangayomiMangaIndex {
  const MangayomiMangaIndex({
    required this.entries,
    required this.errors,
  });

  final List<MangayomiMangaCatalogueEntry> entries;
  final List<String> errors;

  factory MangayomiMangaIndex.parse(
    String body, {
    required Uri repositoryUri,
  }) {
    if (utf8.encode(body).length > 5 * 1024 * 1024) {
      throw const FormatException('Repository index is too large.');
    }

    final decoded = jsonDecode(body);
    if (decoded is! List || decoded.length > 10000) {
      throw const FormatException('Invalid Mangayomi repository index.');
    }

    final entries = <MangayomiMangaCatalogueEntry>[];
    final errors = <String>[];
    final seen = <String, String>{};

    for (var i = 0; i < decoded.length; i++) {
      try {
        final raw = decoded[i];
        if (raw is! Map) {
          throw const FormatException('Entry must be an object.');
        }

        final json = Map<String, dynamic>.from(raw);
        final type = json['itemType'];

        if (type is! int || type < 0 || type > 2) {
          throw const FormatException('Invalid content type.');
        }

        // This catalogue intentionally excludes anime/video and novels.
        if (type != 0) continue;

        final entry = MangayomiMangaCatalogueEntry.fromJson(
          json,
          repositoryUri: repositoryUri,
        );

        final fingerprint = jsonEncode(entry.toManifest());
        final previous = seen[entry.key];

        if (previous != null) {
          if (previous != fingerprint) {
            throw FormatException(
              'Conflicting duplicate manga source: ${entry.name}',
            );
          }
          continue;
        }

        seen[entry.key] = fingerprint;
        entries.add(entry);
      } catch (error) {
        errors.add('Entry ${i + 1}: $error');
      }
    }

    return MangayomiMangaIndex(
      entries: List.unmodifiable(entries),
      errors: List.unmodifiable(errors),
    );
  }
}

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'mangayomi_manga_catalogue.dart';
import 'mangayomi_repository_catalogue_service.dart';

class MangayomiSavedSource {
  const MangayomiSavedSource({
    required this.entry,
    required this.enabled,
    required this.installedAt,
  });

  final MangayomiMangaCatalogueEntry entry;
  final bool enabled;
  final DateTime installedAt;

  MangayomiSavedSource copyWith({
    bool? enabled,
  }) {
    return MangayomiSavedSource(
      entry: entry,
      enabled: enabled ?? this.enabled,
      installedAt: installedAt,
    );
  }

  Map<String, Object?> toJson() => {
        'repository': entry.repository.toString(),
        'manifest': entry.toManifest(),
        'enabled': enabled,
        'installedAt': installedAt.toUtc().toIso8601String(),
      };

  factory MangayomiSavedSource.fromJson(Map<String, dynamic> json) {
    final repositoryValue = json['repository'];
    final manifestValue = json['manifest'];
    final enabledValue = json['enabled'];
    final installedAtValue = json['installedAt'];

    if (repositoryValue is! String ||
        manifestValue is! Map ||
        enabledValue is! bool ||
        installedAtValue is! String) {
      throw const FormatException('Invalid managed manga source.');
    }

    // Validate the URL as a supported repository, but preserve the exact
    // index URI because relative manifest URLs were resolved against it.
    MangayomiRepository.fromUrl(repositoryValue);
    final repositoryUri = Uri.parse(repositoryValue);
    final manifest = Map<String, dynamic>.from(manifestValue);

    return MangayomiSavedSource(
      entry: MangayomiMangaCatalogueEntry.fromJson(
        manifest,
        repositoryUri: repositoryUri,
      ),
      enabled: enabledValue,
      installedAt: DateTime.parse(installedAtValue).toUtc(),
    );
  }
}

class MangayomiExtensionManager {
  MangayomiExtensionManager({
    MangayomiRepositoryCatalogueService? catalogueService,
    FlutterSecureStorage? storage,
  })  : _catalogueService =
            catalogueService ?? MangayomiRepositoryCatalogueService(),
        _storage = storage ?? const FlutterSecureStorage(),
        _ownsCatalogueService = catalogueService == null;

  static const _repositoriesKey =
      'anime_friends_mangayomi_repositories_v1';
  static const _installedKey =
      'anime_friends_mangayomi_installed_sources_v1';

  final MangayomiRepositoryCatalogueService _catalogueService;
  final FlutterSecureStorage _storage;
  final bool _ownsCatalogueService;

  final Map<String, MangayomiRepository> _repositories = {};
  final Map<String, MangayomiRepositoryCatalogueResult> _catalogues = {};
  final Map<String, String> _repositoryFetchErrors = {};
  final Map<String, MangayomiSavedSource> _installed = {};

  Future<void>? _initialization;
  bool _disposed = false;

  List<MangayomiRepository> get repositories =>
      List.unmodifiable(_repositories.values);

  List<MangayomiSavedSource> get savedSources =>
      List.unmodifiable(_installed.values);

  List<MangayomiMangaCatalogueEntry> get catalogueEntries {
    final entries = <String, MangayomiMangaCatalogueEntry>{};

    for (final catalogue in _catalogues.values) {
      for (final entry in catalogue.entries) {
        entries.putIfAbsent(entry.key, () => entry);
      }
    }

    return List.unmodifiable(entries.values);
  }

  List<String> get repositoryErrors => [
        for (final catalogue in _catalogues.entries)
          for (final error in catalogue.value.errors)
            '${catalogue.key}: $error',
        for (final error in _repositoryFetchErrors.entries)
          '${error.key}: ${error.value}',
      ];

  Future<void> initialize() async {
    if (_disposed) {
      throw StateError('Mangayomi manager has been disposed.');
    }

    final existing = _initialization;
    if (existing != null) {
      await existing;
      return;
    }

    final pending = _load();
    _initialization = pending;

    try {
      await pending;
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Future<void> _load() async {
    final repositoryJson = await _storage.read(key: _repositoriesKey);
    final installedJson = await _storage.read(key: _installedKey);

    // Build temporary state first. Publish only after both records are parsed.
    final loadedRepositories = <String, MangayomiRepository>{};
    final loadedSources = <String, MangayomiSavedSource>{};

    if (repositoryJson != null && repositoryJson.isNotEmpty) {
      final decoded = jsonDecode(repositoryJson);

      if (decoded is! List || decoded.length > 100) {
        throw const FormatException('Invalid saved repository list.');
      }

      for (final value in decoded) {
        if (value is! String) continue;

        try {
          final repository = MangayomiRepository.fromUrl(value);
          loadedRepositories[repository.url.toString()] = repository;
        } catch (_) {
          // Ignore invalid legacy entries without preventing startup.
        }
      }
    }

    if (installedJson != null && installedJson.isNotEmpty) {
      final decoded = jsonDecode(installedJson);

      if (decoded is! List || decoded.length > 5000) {
        throw const FormatException('Invalid installed source list.');
      }

      for (final value in decoded) {
        if (value is! Map) continue;

        try {
          final managed = MangayomiSavedSource.fromJson(
            Map<String, dynamic>.from(value),
          );
          loadedSources[managed.entry.key] = managed;
        } catch (_) {
          // Keep other installed entries if one saved entry is malformed.
        }
      }
    }

    _repositories
      ..clear()
      ..addAll(loadedRepositories);
    _installed
      ..clear()
      ..addAll(loadedSources);
  }

  Future<void> addRepository(String value) async {
    await initialize();

    if (_repositories.length >= 100) {
      throw StateError('The repository limit has been reached.');
    }

    final repository = MangayomiRepository.fromUrl(value);
    final key = repository.url.toString();

    if (_repositories.containsKey(key)) {
      throw StateError('This repository is already added.');
    }

    _repositories[key] = repository;

    try {
      await _saveRepositories();
    } catch (_) {
      _repositories.remove(key);
      rethrow;
    }
  }

  Future<void> removeRepository(String value) async {
    await initialize();

    final repository = MangayomiRepository.fromUrl(value);
    final key = repository.url.toString();

    final previousRepository = _repositories.remove(key);
    final previousCatalogue = _catalogues.remove(key);
    final previousFetchError = _repositoryFetchErrors.remove(key);

    if (previousRepository == null) return;

    try {
      await _saveRepositories();
    } catch (_) {
      _repositories[key] = previousRepository;
      if (previousCatalogue != null) {
        _catalogues[key] = previousCatalogue;
      }
      if (previousFetchError != null) {
        _repositoryFetchErrors[key] = previousFetchError;
      }
      rethrow;
    }
  }

  Future<MangayomiRepositoryCatalogueResult> refreshRepository(
    String value,
  ) async {
    await initialize();

    final repository = MangayomiRepository.fromUrl(value);
    final key = repository.url.toString();

    if (!_repositories.containsKey(key)) {
      throw StateError('Repository has not been added.');
    }

    try {
      final result = await _catalogueService.fetch(repository);
      _catalogues[key] = result;
      _repositoryFetchErrors.remove(key);
      return result;
    } catch (error) {
      _repositoryFetchErrors[key] = error.toString();
      rethrow;
    }
  }

  Future<void> refreshAll() async {
    await initialize();

    for (final repository in _repositories.values.toList()) {
      try {
        await refreshRepository(repository.url.toString());
      } catch (_) {
        // Continue refreshing; failures are available through repositoryErrors.
      }
    }
  }

  MangayomiMangaCatalogueEntry? findCatalogueEntry(String key) {
    for (final entry in catalogueEntries) {
      if (entry.key == key) return entry;
    }
    return null;
  }

  Future<void> saveSourceMetadata(String key) async {
    await initialize();

    final entry = findCatalogueEntry(key);
    if (entry == null) {
      throw StateError('Source is not present in a refreshed catalogue.');
    }

    final existing = _installed[key];

    // Refresh metadata even when the source version is unchanged.
    // Preserve the user's enabled state and original installation date.
    if (existing != null &&
        jsonEncode(existing.entry.toManifest()) ==
            jsonEncode(entry.toManifest())) {
      return;
    }

    final managed = MangayomiSavedSource(
      entry: entry,
      enabled: existing?.enabled ?? true,
      installedAt: existing?.installedAt ?? DateTime.now().toUtc(),
    );

    _installed[key] = managed;

    try {
      await _saveInstalled();
    } catch (_) {
      if (existing == null) {
        _installed.remove(key);
      } else {
        _installed[key] = existing;
      }
      rethrow;
    }
  }

  Future<void> removeSourceMetadata(String key) async {
    await initialize();

    final existing = _installed.remove(key);
    if (existing == null) return;

    try {
      await _saveInstalled();
    } catch (_) {
      _installed[key] = existing;
      rethrow;
    }
  }

  Future<void> setEnabled(String key, bool enabled) async {
    await initialize();

    final existing = _installed[key];
    if (existing == null) {
      throw StateError('Source is not in the managed library.');
    }

    _installed[key] = existing.copyWith(enabled: enabled);

    try {
      await _saveInstalled();
    } catch (_) {
      _installed[key] = existing;
      rethrow;
    }
  }

  Future<void> _saveRepositories() async {
    await _storage.write(
      key: _repositoriesKey,
      value: jsonEncode(
        _repositories.values.map((repository) => repository.url.toString())
            .toList(),
      ),
    );
  }

  Future<void> _saveInstalled() async {
    await _storage.write(
      key: _installedKey,
      value: jsonEncode(
        _installed.values.map((source) => source.toJson()).toList(),
      ),
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_ownsCatalogueService) {
      _catalogueService.dispose();
    }
  }
}

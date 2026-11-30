class ExtensionManifest {
  const ExtensionManifest({
    required this.id,
    required this.name,
    required this.description,
    required this.author,
    required this.version,
    required this.capabilities,
    required this.permissions,
    required this.minAppVersion,
  });

  final String id;
  final String name;
  final String description;
  final String author;
  final String version;
  final List<String> capabilities;
  final List<String> permissions;
  final String minAppVersion;

  static final RegExp _idPattern =
      RegExp(r'^[a-z0-9][a-z0-9._-]{2,63}$');

  static final RegExp _versionPattern =
      RegExp(r'^\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.-]+)?$');

  static const Set<String> supportedCapabilities = {
    'anime_search',
    'anime_details',
    'episode_list',
    'stream_resolve',
    'subtitle_metadata',
    'manga_search',
    'manga_details',
    'chapter_list',
    'page_resolve',
  };

  static const Set<String> supportedPermissions = {
    'network',
  };

  factory ExtensionManifest.fromJson(Map<String, dynamic> json) {
    final id = _requiredText(json, 'id', 64);
    final version = _requiredText(json, 'version', 40);
    final minAppVersion =
        _optionalText(json, 'min_app_version', 40) ?? '1.0.0';

    if (!_idPattern.hasMatch(id)) {
      throw const FormatException('Invalid extension ID.');
    }

    if (!_versionPattern.hasMatch(version) ||
        !_versionPattern.hasMatch(minAppVersion)) {
      throw const FormatException('Invalid extension version.');
    }

    return ExtensionManifest(
      id: id,
      name: _requiredText(json, 'name', 60),
      description: _requiredText(json, 'description', 500),
      author: _requiredText(json, 'author', 60),
      version: version,
      minAppVersion: minAppVersion,
      capabilities: _stringList(
        json,
        'capabilities',
        supportedCapabilities,
      ),
      permissions: _stringList(
        json,
        'permissions',
        supportedPermissions,
      ),
    );
  }

  static String _requiredText(
    Map<String, dynamic> json,
    String key,
    int maxLength,
  ) {
    final value = json[key];

    if (value is! String) {
      throw FormatException('Missing or invalid "$key".');
    }

    final result = value.trim();

    if (result.isEmpty || result.length > maxLength) {
      throw FormatException('Invalid "$key" length.');
    }

    return result;
  }

  static String? _optionalText(
    Map<String, dynamic> json,
    String key,
    int maxLength,
  ) {
    final value = json[key];

    if (value == null) return null;

    if (value is! String ||
        value.trim().isEmpty ||
        value.trim().length > maxLength) {
      throw FormatException('Invalid "$key".');
    }

    return value.trim();
  }

  static List<String> _stringList(
    Map<String, dynamic> json,
    String key,
    Set<String> allowed,
  ) {
    final value = json[key];

    if (value == null) return const [];

    if (value is! List || value.length > 10) {
      throw FormatException('Invalid "$key" list.');
    }

    final result = <String>[];

    for (final item in value) {
      if (item is! String || !allowed.contains(item)) {
        throw FormatException('Unsupported entry in "$key".');
      }

      if (!result.contains(item)) {
        result.add(item);
      }
    }

    return List.unmodifiable(result);
  }
}

class ExtensionRepositoryManifest {
  const ExtensionRepositoryManifest({
    required this.repositoryId,
    required this.name,
    required this.description,
    required this.extensions,
  });

  final String repositoryId;
  final String name;
  final String description;
  final List<ExtensionManifest> extensions;

  factory ExtensionRepositoryManifest.fromJson(
    Map<String, dynamic> json,
  ) {
    if (json['schema_version'] != 1) {
      throw const FormatException(
        'Unsupported repository manifest version.',
      );
    }

    final repository = json['repository'];

    if (repository is! Map) {
      throw const FormatException('Missing repository information.');
    }

    final repositoryJson = Map<String, dynamic>.from(repository);
    final repositoryId =
        ExtensionManifest._requiredText(repositoryJson, 'id', 64);

    if (!RegExp(r'^[a-z0-9][a-z0-9._-]{2,63}$')
        .hasMatch(repositoryId)) {
      throw const FormatException('Invalid repository ID.');
    }

    final rawExtensions = json['extensions'];

    if (rawExtensions is! List || rawExtensions.length > 200) {
      throw const FormatException('Invalid extensions list.');
    }

    final extensions = <ExtensionManifest>[];
    final ids = <String>{};

    for (final item in rawExtensions) {
      if (item is! Map) {
        throw const FormatException('Invalid extension entry.');
      }

      final extension = ExtensionManifest.fromJson(
        Map<String, dynamic>.from(item),
      );

      if (!ids.add(extension.id)) {
        throw FormatException(
          'Duplicate extension ID: ${extension.id}',
        );
      }

      extensions.add(extension);
    }

    return ExtensionRepositoryManifest(
      repositoryId: repositoryId,
      name: ExtensionManifest._requiredText(
        repositoryJson,
        'name',
        60,
      ),
      description: ExtensionManifest._requiredText(
        repositoryJson,
        'description',
        300,
      ),
      extensions: List.unmodifiable(extensions),
    );
  }
}

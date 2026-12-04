import 'dart:io';

bool isPublicHttpsUri(Uri uri) {
  if (uri.scheme.toLowerCase() != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return false;
  }

  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');

  if (host == 'localhost' ||
      host.endsWith('.localhost') ||
      host.endsWith('.local')) {
    return false;
  }

  final address = InternetAddress.tryParse(host);

  if (address == null) {
    return true;
  }

  final bytes = address.rawAddress;

  if (address.type == InternetAddressType.IPv4) {
    final a = bytes[0];
    final b = bytes[1];

    return a != 0 &&
        a != 10 &&
        a != 127 &&
        a < 224 &&
        !(a == 169 && b == 254) &&
        !(a == 172 && b >= 16 && b <= 31) &&
        !(a == 192 && b == 168) &&
        !(a == 100 && b >= 64 && b <= 127);
  }

  // Reject IPv4-mapped IPv6 addresses when their IPv4 address is private.
  final isMappedIpv4 = bytes.length == 16 &&
      bytes.take(10).every((byte) => byte == 0) &&
      bytes[10] == 255 &&
      bytes[11] == 255;

  if (isMappedIpv4) {
    final a = bytes[12];
    final b = bytes[13];

    return a != 0 &&
        a != 10 &&
        a != 127 &&
        a < 224 &&
        !(a == 169 && b == 254) &&
        !(a == 172 && b >= 16 && b <= 31) &&
        !(a == 192 && b == 168) &&
        !(a == 100 && b >= 64 && b <= 127);
  }

  // Reject unspecified, loopback, unique-local, link-local and multicast.
  final isUnspecified = bytes.every((byte) => byte == 0);
  final isLoopback = bytes.take(15).every((byte) => byte == 0) &&
      bytes[15] == 1;
  final isUniqueLocal = (bytes[0] & 0xfe) == 0xfc;
  final isLinkLocal = bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80;
  final isMulticast = bytes[0] == 0xff;

  return !isUnspecified &&
      !isLoopback &&
      !isUniqueLocal &&
      !isLinkLocal &&
      !isMulticast;
}

class MangaExtensionManifest {
  const MangaExtensionManifest({
    required this.id,
    required this.name,
    required this.version,
    required this.language,
    required this.description,
    required this.packageUrl,
    required this.sha256,
    required this.apiVersion,
    required this.capabilities,
  });

  final String id;
  final String name;
  final String version;
  final String language;
  final String description;
  final Uri packageUrl;
  final String sha256;
  final int apiVersion;
  final List<String> capabilities;

  static const supportedApiVersion = 1;

  static const supportedCapabilities = <String>{
    'manga.search',
    'manga.chapters',
    'manga.pages',
  };

  factory MangaExtensionManifest.fromJson(
    Map<String, dynamic> json, {
    required Uri repositoryUri,
  }) {
    String requiredString(String key) {
      final value = json[key];

      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Invalid extension field: $key');
      }

      return value.trim();
    }

    final id = requiredString('id');
    final version = requiredString('version');
    final apiVersion = json['apiVersion'];
    final rawCapabilities = json['capabilities'];

    if (!RegExp(r'^[a-zA-Z0-9_.-]{3,120}$').hasMatch(id)) {
      throw const FormatException('Invalid extension ID.');
    }

    if (!RegExp(r'^\d+\.\d+\.\d+(?:[-+][a-zA-Z0-9.-]+)?$')
        .hasMatch(version)) {
      throw const FormatException('Invalid extension version.');
    }

    if (apiVersion is! int || apiVersion < 1) {
      throw const FormatException('Invalid extension API version.');
    }

    if (rawCapabilities is! List ||
        rawCapabilities.any((value) => value is! String)) {
      throw const FormatException('Invalid extension capabilities.');
    }

    final capabilities = rawCapabilities
        .cast<String>()
        .map((value) => value.trim())
        .toSet()
        .toList(growable: false);

    if (capabilities.isEmpty ||
        capabilities.any(
          (value) => !supportedCapabilities.contains(value),
        )) {
      throw const FormatException(
        'The extension declares unsupported capabilities.',
      );
    }

    final packageUri = repositoryUri.resolve(
      requiredString('packageUrl'),
    );

    if (!isPublicHttpsUri(packageUri)) {
      throw const FormatException(
        'Extension packages must use a public HTTPS URL.',
      );
    }

    final sha256 = requiredString('sha256').toLowerCase();

    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(sha256)) {
      throw const FormatException('Invalid SHA-256 package checksum.');
    }

    return MangaExtensionManifest(
      id: id,
      name: requiredString('name'),
      version: version,
      language: requiredString('language'),
      description: requiredString('description'),
      packageUrl: packageUri,
      sha256: sha256,
      apiVersion: apiVersion,
      capabilities: List.unmodifiable(capabilities),
    );
  }

  bool get isApiCompatible => apiVersion == supportedApiVersion;
}

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../domain/manga_extension_manifest.dart';
import 'mangayomi_manga_catalogue.dart';

class MangayomiRepository {
  const MangayomiRepository({
    required this.name,
    required this.url,
  });

  final String name;
  final Uri url;

  factory MangayomiRepository.fromUrl(String value) {
    final uri = Uri.tryParse(value.trim());

    if (uri == null ||
        !isPublicHttpsUri(uri) ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.hasPort && uri.port != 443)) {
      throw const FormatException(
        'Repository must be a public HTTPS directory or index URL.',
      );
    }

    const indexNames = {
      'index.json',
      'manga_index.json',
    };

    final segments = uri.pathSegments;
    final normalized = segments.isNotEmpty &&
            indexNames.contains(segments.last)
        ? uri.replace(
            path: '${segments.sublist(0, segments.length - 1).join('/')}/',
          )
        : uri;

    return MangayomiRepository(
      name: uri.host,
      url: normalized,
    );
  }

  List<Uri> get indexUrls {
    if (url.path.toLowerCase().endsWith('.json')) {
      return [url];
    }

    final basePath = url.path.endsWith('/')
        ? url.path
        : '${url.path}/';

    return [
      url.replace(path: '${basePath}index.json'),
      url.replace(path: '${basePath}manga_index.json'),
    ];
  }
}

class MangayomiRepositoryCatalogueResult {
  const MangayomiRepositoryCatalogueResult({
    required this.repository,
    required this.entries,
    required this.errors,
  });

  final MangayomiRepository repository;
  final List<MangayomiMangaCatalogueEntry> entries;
  final List<String> errors;
}

class MangayomiRepositoryCatalogueService {
  MangayomiRepositoryCatalogueService({
    http.Client? client,
    Future<List<InternetAddress>> Function(String host)? lookupHost,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _lookupHost = lookupHost ?? InternetAddress.lookup;

  final http.Client _client;
  final bool _ownsClient;
  final Future<List<InternetAddress>> Function(String host) _lookupHost;

  static const _maximumIndexBytes = 5 * 1024 * 1024;
  static const _requestTimeout = Duration(seconds: 20);

  Future<MangayomiRepositoryCatalogueResult> fetch(
    MangayomiRepository repository,
  ) async {
    await _validatePublicDestination(repository.url);

    final entries = <String, MangayomiMangaCatalogueEntry>{};
    final errors = <String>[];
    var foundIndex = false;

    for (final indexUrl in repository.indexUrls) {
      final request = http.Request('GET', indexUrl)
        ..followRedirects = false
        ..headers['accept'] = 'application/json';

      final response = await _client
          .send(request)
          .timeout(_requestTimeout);

      if (response.statusCode == 404 && repository.indexUrls.length > 1) {
        await response.stream.drain<void>();
        continue;
      }

      if (response.statusCode != 200) {
        await response.stream.drain<void>();
        throw Exception(
          'Repository request failed with HTTP ${response.statusCode}.',
        );
      }

      foundIndex = true;

      if (response.contentLength != null &&
          response.contentLength! > _maximumIndexBytes) {
        await response.stream.drain<void>();
        throw const FormatException('Repository index is too large.');
      }

      final bytes = <int>[];
      await for (final chunk
          in response.stream.timeout(_requestTimeout)) {
        bytes.addAll(chunk);
        if (bytes.length > _maximumIndexBytes) {
          throw const FormatException('Repository index is too large.');
        }
      }

      final parsed = MangayomiMangaIndex.parse(
        utf8.decode(bytes),
        repositoryUri: indexUrl,
      );

      errors.addAll(parsed.errors);

      for (final entry in parsed.entries) {
        final previous = entries[entry.key];

        if (previous == null) {
          entries[entry.key] = entry;
        } else if (jsonEncode(previous.toManifest()) !=
            jsonEncode(entry.toManifest())) {
          errors.add(
            'Conflicting source ${entry.name} appears in multiple indexes.',
          );
        }
      }
    }

    if (!foundIndex) {
      throw const FormatException(
        'No supported repository index was found.',
      );
    }

    return MangayomiRepositoryCatalogueResult(
      repository: repository,
      entries: List.unmodifiable(entries.values),
      errors: List.unmodifiable(errors),
    );
  }

  Future<void> _validatePublicDestination(Uri uri) async {
    final literal = InternetAddress.tryParse(uri.host);
    final addresses = literal == null
        ? await _lookupHost(uri.host).timeout(_requestTimeout)
        : <InternetAddress>[literal];

    if (addresses.isEmpty ||
        addresses.any((address) => !_isPublicAddress(address))) {
      throw const FormatException(
        'Repository host does not resolve exclusively to public addresses.',
      );
    }
  }

  bool _isPublicAddress(InternetAddress address) {
    final bytes = address.rawAddress;

    if (address.type == InternetAddressType.IPv4) {
      final a = bytes[0];
      final b = bytes[1];
      final c = bytes[2];

      if (a == 0 || a == 10 || a == 127 || a >= 224) return false;
      if (a == 100 && b >= 64 && b <= 127) return false;
      if (a == 169 && b == 254) return false;
      if (a == 172 && b >= 16 && b <= 31) return false;
      if (a == 192 && b == 168) return false;
      if (a == 192 && b == 0 && c <= 2) return false;
      if (a == 192 && b == 88 && c == 99) return false;
      if (a == 198 && (b == 18 || b == 19)) return false;
      if (a == 198 && b == 51 && c == 100) return false;
      if (a == 203 && b == 0 && c == 113) return false;

      return true;
    }

    final isAllZero = bytes.every((byte) => byte == 0);
    final isLoopback = bytes.take(15).every((byte) => byte == 0) &&
        bytes[15] == 1;
    final isMappedIpv4 = bytes.take(10).every((byte) => byte == 0) &&
        bytes[10] == 255 &&
        bytes[11] == 255;
    final isUniqueLocal = (bytes[0] & 0xfe) == 0xfc;
    final isLinkLocal = bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80;
    final isMulticast = bytes[0] == 0xff;
    final isDocumentation = bytes[0] == 0x20 &&
        bytes[1] == 0x01 &&
        bytes[2] == 0x0d &&
        bytes[3] == 0xb8;

    return !isAllZero &&
        !isLoopback &&
        !isMappedIpv4 &&
        !isUniqueLocal &&
        !isLinkLocal &&
        !isMulticast &&
        !isDocumentation;
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}

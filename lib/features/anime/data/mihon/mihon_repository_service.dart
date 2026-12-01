import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class MihonExtensionEntry {
  const MihonExtensionEntry({
    required this.repository,
    required this.name,
    required this.packageName,
    required this.version,
    required this.versionCode,
    required this.apkUrl,
    required this.sources,
  });

  final String repository;
  final String name;
  final String packageName;
  final String version;
  final int versionCode;
  final String apkUrl;
  final List<String> sources;
}

class MihonRepositoryService {
  MihonRepositoryService({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  static const int _maxBytes = 20 * 1024 * 1024;

  static const List<String> defaultRepositories = [
    'https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.pb',
    'https://raw.githubusercontent.com/FelipeGFA/extensoes/repo/index.pb',
  ];

  Future<List<MihonExtensionEntry>> loadAll() async {
    final result = <MihonExtensionEntry>[];
    for (final url in defaultRepositories) {
      try {
        result.addAll(await loadRepository(url));
      } catch (_) {
        // One unavailable repository must not block the others.
      }
    }
    return result;
  }

  Future<List<MihonExtensionEntry>> loadRepository(String rawUrl) async {
    var uri = _httpsUri(rawUrl);
    var bytes = await _getBytes(uri);

    if (uri.path.endsWith('.json')) {
      final json = jsonDecode(utf8.decode(bytes));
      if (json is! Map || json['index_v2'] is! String) {
        throw const FormatException('Repository has no index_v2 catalogue.');
      }
      uri = _httpsUri(json['index_v2'] as String);
      bytes = await _getBytes(uri);
    }

    final store = _fields(bytes);
    final repositoryName = _string(store, 1) ?? 'Mihon repository';

    var listBytes = _bytes(store, 101);
    final listUrl = _string(store, 102);
    if (listBytes == null && listUrl != null) {
      listBytes = await _getBytes(_httpsUri(listUrl));
    }
    if (listBytes == null) {
      throw const FormatException('Mihon extension list is missing.');
    }

    final listFields = _fields(listBytes);
    final entries = <MihonExtensionEntry>[];

    for (final extensionBytes in _allBytes(listFields, 1)) {
      final fields = _fields(extensionBytes);
      final name = _string(fields, 1);
      final packageName = _string(fields, 2);
      final resources = _bytes(fields, 3);
      // Require an explicit safe content-warning value.
      // Missing or unknown warning metadata is excluded.
      final contentWarning = _number(fields, 7);
      if (contentWarning != 0) continue;
      final versionCode = _number(fields, 5) ?? 0;
      final version = _string(fields, 6) ?? versionCode.toString();

      if (name == null || packageName == null || resources == null) {
        continue;
      }

      final resourceFields = _fields(resources);
      final apkUrl = _string(resourceFields, 1);
      if (apkUrl == null) continue;

      final parsedApk = Uri.tryParse(apkUrl);
      if (parsedApk == null ||
          parsedApk.scheme != 'https' ||
          parsedApk.host.isEmpty ||
          parsedApk.userInfo.isNotEmpty) {
        continue;
      }

      final sourceNames = <String>[];
      for (final sourceBytes in _allBytes(fields, 8)) {
        final source = _fields(sourceBytes);
        final sourceName = _string(source, 2);
        if (sourceName != null && sourceName.isNotEmpty) {
          sourceNames.add(sourceName);
        }
      }

      entries.add(MihonExtensionEntry(
        repository: repositoryName,
        name: name,
        packageName: packageName,
        version: version,
        versionCode: versionCode,
        apkUrl: apkUrl,
        sources: List.unmodifiable(sourceNames),
      ));
    }
    return entries;
  }

  Uri _httpsUri(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('Only public HTTPS repository URLs are allowed.');
    }
    return uri;
  }

  Future<Uint8List> _getBytes(Uri uri) async {
    final request = http.Request('GET', uri);
    final response = await _client.send(request).timeout(
      const Duration(seconds: 25),
    );
    if (response.request?.url.scheme != 'https') {
      throw const FormatException('Repository redirected away from HTTPS.');
    }
    if (response.statusCode != 200) {
      throw FormatException('Repository request failed: ${response.statusCode}');
    }
    if (response.contentLength != null &&
        response.contentLength! > _maxBytes) {
      throw const FormatException('Repository catalogue is too large.');
    }

    final data = <int>[];
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 25),
    )) {
      data.addAll(chunk);
      if (data.length > _maxBytes) {
        throw const FormatException('Repository catalogue is too large.');
      }
    }
    return Uint8List.fromList(data);
  }

  Map<int, List<Object>> _fields(Uint8List data) {
    final result = <int, List<Object>>{};
    var offset = 0;

    while (offset < data.length) {
      final tag = _readVarint(data, offset);
      offset = tag.$2;
      final field = tag.$1 >> 3;
      final wire = tag.$1 & 7;
      if (field == 0) throw const FormatException('Invalid protobuf field.');

      Object value;
      if (wire == 0) {
        final decoded = _readVarint(data, offset);
        value = decoded.$1;
        offset = decoded.$2;
      } else if (wire == 2) {
        final length = _readVarint(data, offset);
        offset = length.$2;
        if (length.$1 < 0 || length.$1 > data.length - offset) {
          throw const FormatException('Invalid protobuf length.');
        }
        value = Uint8List.fromList(data.sublist(offset, offset + length.$1));
        offset += length.$1;
      } else if (wire == 1) {
        if (data.length - offset < 8) {
          throw const FormatException('Invalid protobuf fixed64.');
        }
        offset += 8;
        continue;
      } else if (wire == 5) {
        if (data.length - offset < 4) {
          throw const FormatException('Invalid protobuf fixed32.');
        }
        offset += 4;
        continue;
      } else {
        throw const FormatException('Unsupported protobuf wire type.');
      }
      result.putIfAbsent(field, () => <Object>[]).add(value);
    }
    return result;
  }

  (int, int) _readVarint(Uint8List data, int offset) {
    var value = 0;
    var shift = 0;
    while (offset < data.length && shift < 64) {
      final byte = data[offset++];
      value |= (byte & 0x7f) << shift;
      if ((byte & 0x80) == 0) return (value, offset);
      shift += 7;
    }
    throw const FormatException('Invalid protobuf varint.');
  }

  Object? _firstValue(Map<int, List<Object>> fields, int number) {
    final values = fields[number];
    return values == null || values.isEmpty ? null : values.first;
  }

  String? _string(Map<int, List<Object>> fields, int number) {
    final value = _firstValue(fields, number);
    if (value is Uint8List) {
      try {
        return utf8.decode(value);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Uint8List? _bytes(Map<int, List<Object>> fields, int number) {
    final value = _firstValue(fields, number);
    return value is Uint8List ? value : null;
  }

  List<Uint8List> _allBytes(Map<int, List<Object>> fields, int number) {
    return (fields[number] ?? const [])
        .whereType<Uint8List>()
        .toList();
  }

  int? _number(Map<int, List<Object>> fields, int number) {
    final value = _firstValue(fields, number);
    return value is int ? value : null;
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}

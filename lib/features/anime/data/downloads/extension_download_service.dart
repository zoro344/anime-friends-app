import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../yuzono/yuzono_repository_service.dart';

class DownloadedExtension {
  const DownloadedExtension({
    required this.packageName,
    required this.name,
    required this.version,
    required this.language,
    required this.filePath,
    required this.downloadedAt,
  });

  final String packageName;
  final String name;
  final String version;
  final String language;
  final String filePath;
  final String downloadedAt;

  factory DownloadedExtension.fromJson(Map<String, dynamic> json) {
    return DownloadedExtension(
      packageName: json['packageName'] as String,
      name: json['name'] as String,
      version: json['version'] as String,
      language: json['language'] as String,
      filePath: json['filePath'] as String,
      downloadedAt: json['downloadedAt'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
        'packageName': packageName,
        'name': name,
        'version': version,
        'language': language,
        'filePath': filePath,
        'downloadedAt': downloadedAt,
      };
}

class ExtensionDownloadService {
  ExtensionDownloadService({
    http.Client? client,
    FlutterSecureStorage? storage,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _storage = storage ?? const FlutterSecureStorage();

  static const _recordsKey = 'anime_friends_extension_downloads_v1';
  static const int _maxDownloadBytes = 100 * 1024 * 1024;

  final http.Client _client;
  final bool _ownsClient;
  final FlutterSecureStorage _storage;

  Future<List<DownloadedExtension>> getDownloads() async {
    final raw = await _storage.read(key: _recordsKey);
    if (raw == null || raw.isEmpty) return [];

    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      throw const FormatException('Invalid extension download records.');
    }

    final result = <DownloadedExtension>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      try {
        final record = DownloadedExtension.fromJson(
          Map<String, dynamic>.from(item),
        );
        if (await File(record.filePath).exists()) result.add(record);
      } catch (_) {
        continue;
      }
    }
    await _saveRecords(result);
    return result;
  }

  Future<DownloadedExtension> download(YuzonoExtensionEntry entry) {
    return downloadPackage(
      packageName: entry.packageName,
      name: entry.name,
      version: entry.version,
      language: entry.language,
      apkUrl: entry.apk,
    );
  }

  Future<DownloadedExtension> downloadPackage({
    required String packageName,
    required String name,
    required String version,
    required String language,
    required String apkUrl,
  }) async {
    final uri = Uri.tryParse(apkUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const HttpException('Extension download URL must use HTTPS.');
    }

    final directory = await getApplicationSupportDirectory();
    final targetDirectory = Directory(
      '${directory.path}/extension_downloads',
    );
    await targetDirectory.create(recursive: true);

    final safeName = packageName.replaceAll(
      RegExp(r'[^a-zA-Z0-9._-]'),
      '_',
    );
    final safeVersion = version.replaceAll(
      RegExp(r'[^a-zA-Z0-9._-]'),
      '_',
    );
    final uniqueId = DateTime.now().microsecondsSinceEpoch;
    final target = File(
      '${targetDirectory.path}/$safeName-$safeVersion-$uniqueId.apk',
    );
    final temporary = File('${target.path}.part');

    final request = http.Request('GET', uri)
      ..headers['Accept'] = 'application/vnd.android.package-archive';

    try {
      final response = await _client.send(request).timeout(
        const Duration(seconds: 30),
      );

      if (response.request?.url.scheme != 'https') {
        throw const HttpException('Download redirected away from HTTPS.');
      }
      if (response.statusCode != 200) {
        throw HttpException('Download failed (${response.statusCode}).');
      }
      if (response.contentLength != null &&
          response.contentLength! > _maxDownloadBytes) {
        throw const HttpException('Extension package is too large.');
      }

      final sink = temporary.openWrite();
      var received = 0;
      try {
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 45),
        )) {
          received += chunk.length;
          if (received > _maxDownloadBytes) {
            throw const HttpException('Extension package is too large.');
          }
          sink.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      if (received == 0 ||
          (response.contentLength != null &&
              received != response.contentLength)) {
        throw const HttpException('Extension download was incomplete.');
      }

      await temporary.rename(target.path);

      final record = DownloadedExtension(
        packageName: packageName,
        name: name,
        version: version,
        language: language,
        filePath: target.path,
        downloadedAt: DateTime.now().toUtc().toIso8601String(),
      );

      final previousRecords = await getDownloads();
      final records = previousRecords
          .where((item) => item.packageName != packageName)
          .toList()
        ..add(record);
      await _saveRecords(records);

      for (final previous in previousRecords) {
        if (previous.packageName == packageName &&
            previous.filePath != record.filePath) {
          final oldFile = File(previous.filePath);
          if (await oldFile.exists()) await oldFile.delete();
        }
      }
      return record;
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
  }

  Future<void> delete(DownloadedExtension record) async {
    final file = File(record.filePath);
    if (await file.exists()) await file.delete();

    final records = await getDownloads();
    records.removeWhere((item) => item.packageName == record.packageName);
    await _saveRecords(records);
  }

  Future<void> _saveRecords(List<DownloadedExtension> records) async {
    await _storage.write(
      key: _recordsKey,
      value: jsonEncode(records.map((item) => item.toJson()).toList()),
    );
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}

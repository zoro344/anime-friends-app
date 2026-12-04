import 'dart:convert';

import 'package:dio/dio.dart';

class MangaExtensionHttpException implements Exception {
  const MangaExtensionHttpException({
    required this.message,
    this.statusCode,
  });

  final String message;
  final int? statusCode;

  @override
  String toString() {
    final status = statusCode == null ? '' : ' (HTTP $statusCode)';
    return 'MangaExtensionHttpException$status: $message';
  }
}

class MangaExtensionHttpClient {
  MangaExtensionHttpClient({
    required Set<String> allowedHosts,
    Dio? dio,
  })  : _allowedHosts = allowedHosts
            .map((host) => host.trim().toLowerCase())
            .where((host) => host.isNotEmpty)
            .toSet(),
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 25),
                sendTimeout: const Duration(seconds: 15),
                responseType: ResponseType.json,
                headers: const {
                  'Accept': 'application/json',
                  'User-Agent': 'AnimeFriends/1.0',
                },
                followRedirects: false,
                maxRedirects: 0,
                validateStatus: (status) =>
                    status != null && status >= 200 && status < 300,
              ),
            );

  final Set<String> _allowedHosts;
  final Dio _dio;

  Future<Object?> getJson(
    Uri uri, {
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
  }) async {
    _validateUri(uri);

    try {
      final response = await _dio.get<dynamic>(
        uri.toString(),
        queryParameters: queryParameters,
        options: Options(
          responseType: ResponseType.json,
          headers: headers,
          followRedirects: false,
          maxRedirects: 0,
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
        ),
      );

      final data = response.data;

      if (data is Map || data is List) {
        return data;
      }

      if (data is String) {
        try {
          final decoded = jsonDecode(data);
          if (decoded is Map || decoded is List) {
            return decoded;
          }
        } on FormatException {
          throw const MangaExtensionHttpException(
            message: 'The source returned invalid JSON.',
          );
        }
      }

      throw const MangaExtensionHttpException(
        message: 'The source returned an unsupported JSON response.',
      );
    } on MangaExtensionHttpException {
      rethrow;
    } on DioException catch (error) {
      final status = error.response?.statusCode;

      if (status == 401 || status == 403) {
        throw MangaExtensionHttpException(
          statusCode: status,
          message: 'The source refused the request. Authorized access may '
              'be required; protected checks are not bypassed.',
        );
      }

      if (status == 429) {
        throw const MangaExtensionHttpException(
          statusCode: 429,
          message: 'The source rate-limited the request. Try again later.',
        );
      }

      if (status != null) {
        throw MangaExtensionHttpException(
          statusCode: status,
          message: 'The source returned an unsuccessful HTTP response.',
        );
      }

      throw MangaExtensionHttpException(
        message: 'Network request failed: ${error.type.name}.',
      );
    }
  }

  void _validateUri(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        (uri.hasPort && uri.port != 443)) {
      throw const MangaExtensionHttpException(
        message: 'Only standard HTTPS source URLs are permitted.',
      );
    }

    if (!_allowedHosts.contains(uri.host.toLowerCase())) {
      throw const MangaExtensionHttpException(
        message: 'The request host is not allowlisted for this source.',
      );
    }
  }

  void close() {
    _dio.close(force: true);
  }
}

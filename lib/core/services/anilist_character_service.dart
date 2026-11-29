import 'package:dio/dio.dart';

class AniListCharacter {
  const AniListCharacter({
    required this.name,
    required this.imageUrl,
  });

  final String name;
  final String imageUrl;
}

class AniListCharacterService {
  AniListCharacterService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: 'https://graphql.anilist.co',
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 20),
                sendTimeout: const Duration(seconds: 15),
                headers: const {
                  'Accept': 'application/json',
                  'Content-Type': 'application/json',
                },
              ),
            );

  final Dio _dio;

  static const String _query = r'''
query ($perPage: Int) {
  Page(perPage: $perPage) {
    characters(sort: FAVOURITES_DESC) {
      name {
        full
      }
      image {
        large
      }
      media(type: ANIME, sort: POPULARITY_DESC, perPage: 5) {
        nodes {
          isAdult
        }
      }
    }
  }
}
''';

  Future<List<AniListCharacter>> fetchPopularCharacters({
    int perPage = 30,
  }) async {
    final response = await _dio.post(
      '',
      data: {
        'query': _query,
        'variables': {'perPage': perPage.clamp(1, 50).toInt()},
      },
    );

    final body = response.data;
    if (body is! Map) {
      throw const FormatException('Invalid AniList response.');
    }

    final data = body['data'];
    if (data is! Map || data['Page'] is! Map) {
      throw const FormatException('AniList character data is unavailable.');
    }

    final characters = (data['Page'] as Map)['characters'];
    if (characters is! List) {
      throw const FormatException('Invalid character list.');
    }

    final results = <AniListCharacter>[];

    for (final item in characters) {
      if (item is! Map) continue;

      final nameData = item['name'];
      final imageData = item['image'];
      if (nameData is! Map || imageData is! Map) continue;

      final name = nameData['full'];
      final imageUrl = imageData['large'];

      if (name is! String ||
          name.trim().isEmpty ||
          imageUrl is! String) {
        continue;
      }

      final uri = Uri.tryParse(imageUrl);
      if (uri == null ||
          uri.scheme != 'https' ||
          !uri.host.endsWith('.anilist.co') ||
          !uri.path.startsWith('/file/anilistcdn/character/')) {
        continue;
      }

      final mediaData = item['media'];
      final nodes = mediaData is Map ? mediaData['nodes'] : null;

      // Only show characters when every returned associated anime
      // has an explicit non-adult value.
      if (nodes is! List ||
          nodes.isEmpty ||
          nodes.any(
            (media) =>
                media is! Map || media['isAdult'] != false,
          )) {
        continue;
      }

      results.add(
        AniListCharacter(
          name: name.trim(),
          imageUrl: imageUrl,
        ),
      );
    }

    return results;
  }

  void dispose() {
    _dio.close();
  }
}

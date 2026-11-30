import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../app/app_colors.dart';
import '../../data/sources/json_api_anime_source.dart';
import '../../domain/models/anime_source_models.dart';
import '../../../player/presentation/screens/anime_video_player_screen.dart';

class AnimeWatchTab extends StatefulWidget {
  const AnimeWatchTab({super.key, required this.animeTitle});

  final String animeTitle;

  @override
  State<AnimeWatchTab> createState() => _AnimeWatchTabState();
}

class _AnimeWatchTabState extends State<AnimeWatchTab> {
  static const _storage = FlutterSecureStorage();
  static const _storageKey = 'anime_friends_json_anime_sources_v1';

  final List<JsonApiAnimeSource> _sources = [];
  final Map<String, Future<List<SourceEpisode>>> _episodeRequests = {};
  List<(JsonApiAnimeSource, SourceAnime)> _matches = [];

  bool _loading = true;
  String? _message;

  @override
  void initState() {
    super.initState();
    _restoreAndSearch();
  }

  Future<void> _restoreAndSearch() async {
    try {
      final raw = await _storage.read(key: _storageKey);
      if (raw == null) {
        _message = 'No anime sources have been added yet.';
        return;
      }

      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        throw const FormatException('Saved source list is invalid.');
      }

      for (final item in decoded) {
        if (item is! Map) continue;
        final url = item['url'];
        final name = item['name'];
        if (url is! String || name is! String) continue;

        final uri = Uri.tryParse(url);
        if (uri == null ||
            uri.scheme != 'https' ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty) {
          continue;
        }

        try {
          _sources.add(
            JsonApiAnimeSource(
              id: base64Url.encode(utf8.encode(uri.toString())).replaceAll('=', ''),
              name: name,
              baseUrl: uri,
            ),
          );
        } catch (_) {
          // Ignore an invalid saved source and continue restoring others.
        }
      }

      if (_sources.isEmpty) {
        _message = 'No valid saved anime sources were found.';
        return;
      }

      final results = await Future.wait(
        _sources.map((source) async {
          try {
            final found = await source.searchAnime(widget.animeTitle);
            return found.map((anime) => (source, anime)).toList();
          } catch (_) {
            return <(JsonApiAnimeSource, SourceAnime)>[];
          }
        }),
      );

      _matches = results.expand((items) => items).toList();
      if (_matches.isEmpty) {
        _message = 'No matching anime found in your saved sources.';
      }
    } catch (error) {
      _message = 'Could not load anime sources: $error';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<List<SourceEpisode>> _episodes(
    JsonApiAnimeSource source,
    SourceAnime anime,
  ) {
    final key = '${source.id}:${anime.sourceId}';
    return _episodeRequests.putIfAbsent(
      key,
      () => source.getEpisodes(anime.sourceId),
    );
  }

  Future<void> _play(
    JsonApiAnimeSource source,
    SourceEpisode episode,
  ) async {
    try {
      final resolved = await source.resolveEpisode(episode);
      if (!mounted) return;

      if (resolved.videos.isEmpty) {
        _showMessage('No playable video was returned for this episode.');
        return;
      }

      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AnimeVideoPlayerScreen(
            episode: resolved,
            initialVideo: resolved.videos.first,
          ),
        ),
      );
    } catch (error) {
      if (mounted) _showMessage('Could not load this episode: $error');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  void dispose() {
    for (final source in _sources) {
      source.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.secondary),
      );
    }

    if (_matches.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.play_circle_outline,
                color: Colors.white38,
                size: 54,
              ),
              const SizedBox(height: 14),
              Text(
                _message ?? 'No playable source found.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 8),
              const Text(
                'Add a compatible JSON API anime source in the source manager.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white38),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _message = null;
                    _matches = [];
                  });
                  _restoreAndSearch();
                },
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final match in _matches)
          ExpansionTile(
            key: PageStorageKey('${match.$1.id}:${match.$2.sourceId}'),
            leading: const Icon(
              Icons.video_library_outlined,
              color: AppColors.secondary,
            ),
            title: Text(
              match.$2.title,
              style: const TextStyle(color: Colors.white),
            ),
            subtitle: Text(
              match.$1.name,
              style: const TextStyle(color: Colors.white54),
            ),
            children: [
              FutureBuilder<List<SourceEpisode>>(
                future: _episodes(match.$1, match.$2),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: CircularProgressIndicator(),
                    );
                  }

                  if (snapshot.hasError) {
                    return const ListTile(
                      title: Text(
                        'Could not load episodes',
                        style: TextStyle(color: Colors.white60),
                      ),
                    );
                  }

                  final episodes = snapshot.data ?? [];
                  if (episodes.isEmpty) {
                    return const ListTile(
                      title: Text(
                        'No episodes available',
                        style: TextStyle(color: Colors.white60),
                      ),
                    );
                  }

                  return Column(
                    children: [
                      for (final episode in episodes)
                        ListTile(
                          leading: const Icon(
                            Icons.play_circle_outline,
                            color: AppColors.secondary,
                          ),
                          title: Text(
                            episode.title,
                            style: const TextStyle(color: Colors.white),
                          ),
                          subtitle: Text(
                            'Episode ${episode.episodeNumber}',
                            style: const TextStyle(color: Colors.white54),
                          ),
                          onTap: () => _play(match.$1, episode),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
      ],
    );
  }
}

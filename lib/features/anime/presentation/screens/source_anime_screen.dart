import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../app/app_colors.dart';
import '../../data/sources/json_api_anime_source.dart';
import '../../domain/anime_source.dart';
import '../../domain/anime_source_registry.dart';
import '../../domain/models/anime_source_models.dart';
import '../../../player/presentation/screens/anime_video_player_screen.dart';

class _SourceAnimeResult {
  final AnimeSource source;
  final SourceAnime anime;

  const _SourceAnimeResult(this.source, this.anime);
}

class SourceAnimeScreen extends StatefulWidget {
  const SourceAnimeScreen({super.key});

  @override
  State<SourceAnimeScreen> createState() => _SourceAnimeScreenState();
}

class _SourceAnimeScreenState extends State<SourceAnimeScreen> {
  static const _storage = FlutterSecureStorage();
  static const _storageKey = 'anime_friends_json_anime_sources_v1';

  final AnimeSourceRegistry _registry = AnimeSourceRegistry();
  final TextEditingController _searchController = TextEditingController();

  final Map<String, String> _sourceErrors = {};
  List<_SourceAnimeResult> _results = [];
  String? _selectedSource;
  bool _loading = false;
  bool _restoring = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _restoreSources();
  }

  @override
  void dispose() {
    _searchController.dispose();
    for (final source in _registry.sources) {
      if (source is JsonApiAnimeSource) {
        source.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _restoreSources() async {
    try {
      final raw = await _storage.read(key: _storageKey);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is! Map) continue;
            final url = item['url'];
            final name = item['name'];
            if (url is! String || name is! String) continue;

            final uri = Uri.tryParse(url);
            if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
              continue;
            }

            _registerSource(name, uri);
          }
        }
      }
    } catch (error) {
      _error = 'Could not restore saved sources: $error';
    }

    if (mounted) setState(() => _restoring = false);
  }

  void _registerSource(String name, Uri uri) {
    final id = base64Url
        .encode(utf8.encode(uri.toString()))
        .replaceAll('=', '');

    if (_registry.getSource(id) != null) return;

    _registry.register(
      JsonApiAnimeSource(
        id: id,
        name: name,
        baseUrl: uri,
      ),
    );
  }

  Future<void> _saveSources() async {
    final entries = _registry.sources
        .whereType<JsonApiAnimeSource>()
        .map((source) => {
              'name': source.name,
              'url': source.baseUrl.toString(),
            })
        .toList();

    await _storage.write(
      key: _storageKey,
      value: jsonEncode(entries),
    );
  }

  Future<void> _addSource() async {
    final nameController = TextEditingController();
    final urlController = TextEditingController();

    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add anime source'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Source name',
                hintText: 'My anime API',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlController,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'HTTPS API base URL',
                hintText: 'https://example.com/api',
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'The API must implement the documented JSON endpoints: '
              '/search, /anime/{id}, /anime/{id}/episodes and '
              '/episodes/{id}/streams. Only add sources you trust.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Add source'),
          ),
        ],
      ),
    );

    if (accepted == true) {
      final uri = Uri.tryParse(urlController.text.trim());
      final name = nameController.text.trim();

      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        _showMessage('Enter a valid HTTPS URL.');
      } else {
        final sourceName = name.isEmpty ? uri.host : name;
        _registerSource(sourceName, uri);

        try {
          await _saveSources();
          if (mounted) {
            setState(() {});
            _showMessage('Source saved.');
          }
        } catch (error) {
          _showMessage('Could not save source: $error');
        }
      }
    }

    nameController.dispose();
    urlController.dispose();
  }

  Future<void> _removeSource(AnimeSource source) async {
    _registry.unregister(source.id);
    if (source is JsonApiAnimeSource) source.dispose();

    _results = _results.where((item) {
      return item.source.id != source.id;
    }).toList();

    try {
      await _saveSources();
    } catch (error) {
      _showMessage('Could not save source changes: $error');
    }

    if (mounted) setState(() {});
  }

  Future<void> _search() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      _showMessage('Enter an anime title to search.');
      return;
    }
    if (_registry.isEmpty) {
      _showMessage('Add a compatible source first.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _sourceErrors.clear();
      _results = [];
    });

    final found = <_SourceAnimeResult>[];

    await Future.wait(_registry.sources.map((source) async {
      try {
        final items = await source.searchAnime(query);
        found.addAll(items.map((anime) => _SourceAnimeResult(source, anime)));
      } catch (error) {
        _sourceErrors[source.id] = error.toString();
      }
    }));

    if (!mounted) return;
    setState(() {
      _results = found;
      _loading = false;
      if (found.isEmpty && _sourceErrors.isNotEmpty) {
        _error = 'No results. One or more sources returned errors.';
      }
    });
  }

  Future<void> _openAnime(_SourceAnimeResult result) async {
    final source = result.source;
    final anime = result.anime;

    setState(() => _loading = true);

    try {
      final details = await source.getAnimeDetails(anime.sourceId);
      final episodes = await source.getEpisodes(anime.sourceId);

      if (!mounted) return;
      setState(() => _loading = false);

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.surface,
        builder: (sheetContext) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(sheetContext).size.height * 0.72,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        details?.title ?? anime.title,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (details?.description != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          details!.description!,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        '${episodes.length} episodes',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: episodes.isEmpty
                      ? const Center(child: Text('No episodes available.'))
                      : ListView.builder(
                          itemCount: episodes.length,
                          itemBuilder: (context, index) {
                            final episode = episodes[index];
                            return ListTile(
                              leading: const Icon(Icons.play_circle_outline),
                              title: Text(episode.title),
                              subtitle: Text('Episode ${episode.episodeNumber}'),
                              onTap: () async {
                                Navigator.pop(sheetContext);
                                await _playEpisode(source, episode);
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showMessage('Could not load anime: $error');
    }
  }

  Future<void> _playEpisode(
    AnimeSource source,
    SourceEpisode episode,
  ) async {
    try {
      final resolved = await source.resolveEpisode(episode);
      if (!mounted) return;

      if (resolved.videos.isEmpty) {
        _showMessage('This episode has no playable video.');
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
      if (!mounted) return;
      _showMessage('Could not resolve episode: $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sources = _registry.sources;

    return ColoredBox(
      color: AppColors.background,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Anime Sources',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Add source',
                  onPressed: _addSource,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Search across your sources',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  onPressed: _loading ? null : _search,
                  icon: const Icon(Icons.arrow_forward),
                ),
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          if (sources.isNotEmpty)
            SizedBox(
              height: 58,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                children: sources.map((source) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: InputChip(
                      label: Text(source.name),
                      selected: _selectedSource == source.id,
                      onSelected: (selected) {
                        setState(() {
                          _selectedSource = selected ? source.id : null;
                        });
                      },
                      onDeleted: () => _removeSource(source),
                    ),
                  );
                }).toList(),
              ),
            ),
          if (_loading || _restoring)
            const LinearProgressIndicator(minHeight: 2),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _error!,
                style: const TextStyle(color: Colors.orangeAccent),
              ),
            ),
          if (_sourceErrors.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                '${_sourceErrors.length} source(s) failed. Check their API URLs.',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ),
          Expanded(
            child: _restoring
                ? const SizedBox.shrink()
                : sources.isEmpty
                    ? _emptyState(
                        Icons.extension_outlined,
                        'No anime sources added',
                        'Add a compatible HTTPS JSON API to search and play anime.',
                      )
                    : _results.isEmpty
                        ? _emptyState(
                            Icons.travel_explore,
                            'Search your sources',
                            'Results from compatible sources will appear here.',
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(12),
                            itemCount: _results.where((anime) {
                              return _selectedSource == null ||
                                  anime.source.id == _selectedSource;
                            }).length,
                            itemBuilder: (context, index) {
                              final filtered = _results.where((anime) {
                                return _selectedSource == null ||
                                    anime.source.id == _selectedSource;
                              }).toList();
                              final anime = filtered[index];
                              final source = anime.source;

                              return Card(
                                color: AppColors.surface,
                                child: ListTile(
                                  leading: const CircleAvatar(
                                    child: Icon(Icons.movie_outlined),
                                  ),
                                  title: Text(anime.anime.title),
                                  subtitle: Text(source.name),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => _openAnime(anime),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(IconData icon, String title, String description) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: AppColors.textSecondary),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              description,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

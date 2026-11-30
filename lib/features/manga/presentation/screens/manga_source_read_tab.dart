import 'package:flutter/material.dart';

import '../../../../app/app_colors.dart';
import '../../data/mangayomi/mangayomi_js_source.dart';
import '../../data/mangayomi/mangayomi_source_manager.dart';
import '../../domain/models/manga_source_models.dart';
import 'manga_reader_screen.dart';

class MangaSourceReadTab extends StatefulWidget {
  const MangaSourceReadTab({
    super.key,
    required this.mangaTitle,
  });

  final String mangaTitle;

  @override
  State<MangaSourceReadTab> createState() => _MangaSourceReadTabState();
}

class _MangaSourceMatch {
  const _MangaSourceMatch({
    required this.source,
    required this.title,
    required this.url,
    required this.imageUrl,
  });

  final MangaYomiJsSource source;
  final String title;
  final String url;
  final String imageUrl;
}

class _MangaSourceReadTabState extends State<MangaSourceReadTab> {
  final List<MangaYomiJsSource> _runtimes = [];
  List<_MangaSourceMatch> _matches = [];
  _MangaSourceMatch? _selected;
  bool _loading = true;
  bool _searching = false;
  String _error = '';
  Future<List<MangaChapter>>? _chaptersFuture;

  @override
  void initState() {
    super.initState();
    _loadSources();
  }

  Future<void> _loadSources() async {
    MangaYomiSourceManager? manager;
    try {
      manager = MangaYomiSourceManager();
      final definitions = await manager.getSources();

      for (final definition in definitions) {
        try {
          _runtimes.add(definition.createRuntime());
        } catch (_) {
          // A broken source must not prevent other sources from loading.
        }
      }

      if (!mounted) return;
      setState(() => _loading = false);

      if (_runtimes.isNotEmpty) {
        await _searchSources();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    } finally {
      manager?.dispose();
    }
  }

  Future<void> _searchSources() async {
    if (_runtimes.isEmpty) {
      setState(() {
        _error = 'No compatible manga sources are installed.';
      });
      return;
    }

    setState(() {
      _searching = true;
      _error = '';
      _matches = [];
      _selected = null;
      _chaptersFuture = null;
    });

    final found = <_MangaSourceMatch>[];

    for (final source in _runtimes) {
      try {
        final results = await source.searchManga(widget.mangaTitle);
        for (final result in results) {
          found.add(
            _MangaSourceMatch(
              source: source,
              title: result.name,
              url: result.url,
              imageUrl: result.imageUrl,
            ),
          );
        }
      } catch (_) {
        // Continue searching the remaining installed sources.
      }
    }

    if (!mounted) return;
    setState(() {
      _matches = found;
      _searching = false;
      if (found.isEmpty) {
        _error = 'No matches found. Try another source or title.';
      }
    });
  }

  void _selectMatch(_MangaSourceMatch match) {
    setState(() {
      _selected = match;
      _chaptersFuture = match.source.getChapters(match.url);
    });
  }

  @override
  void dispose() {
    for (final source in _runtimes) {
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

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Available source matches',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Search sources again',
                onPressed: _searching ? null : _searchSources,
                icon: const Icon(Icons.refresh, color: AppColors.secondary),
              ),
            ],
          ),
        ),
        if (_searching) const LinearProgressIndicator(),
        if (_error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _error,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white60),
            ),
          ),
        if (_selected == null)
          Expanded(
            child: _matches.isEmpty
                ? const Center(
                    child: Text(
                      'Install a compatible source from Manga Sources, then search again.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white54),
                    ),
                  )
                : ListView.builder(
                    itemCount: _matches.length,
                    itemBuilder: (context, index) {
                      final match = _matches[index];
                      return ListTile(
                        leading: match.imageUrl.isEmpty
                            ? const Icon(
                                Icons.menu_book_outlined,
                                color: AppColors.secondary,
                              )
                            : Image.network(
                                match.imageUrl,
                                width: 42,
                                height: 58,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Icon(
                                  Icons.menu_book_outlined,
                                  color: AppColors.secondary,
                                ),
                              ),
                        title: Text(
                          match.title,
                          style: const TextStyle(color: Colors.white),
                        ),
                        subtitle: Text(
                          match.source.name,
                          style: const TextStyle(color: Colors.white54),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right,
                          color: Colors.white54,
                        ),
                        onTap: () => _selectMatch(match),
                      );
                    },
                  ),
          )
        else ...[
          ListTile(
            leading: IconButton(
              onPressed: () => setState(() {
                _selected = null;
                _chaptersFuture = null;
              }),
              icon: const Icon(Icons.arrow_back, color: Colors.white),
            ),
            title: Text(
              _selected!.title,
              style: const TextStyle(color: Colors.white),
            ),
            subtitle: Text(
              _selected!.source.name,
              style: const TextStyle(color: Colors.white54),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<MangaChapter>>(
              future: _chaptersFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: AppColors.secondary,
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return const Center(
                    child: Text(
                      'Could not load chapters from this source.',
                      style: TextStyle(color: Colors.white60),
                    ),
                  );
                }
                final chapters = snapshot.data ?? [];
                if (chapters.isEmpty) {
                  return const Center(
                    child: Text(
                      'This source returned no chapters.',
                      style: TextStyle(color: Colors.white60),
                    ),
                  );
                }
                return ListView.separated(
                  itemCount: chapters.length,
                  separatorBuilder: (_, __) =>
                      const Divider(color: Colors.white12, height: 1),
                  itemBuilder: (context, index) {
                    final chapter = chapters[index];
                    return ListTile(
                      leading: const Icon(
                        Icons.menu_book_outlined,
                        color: AppColors.secondary,
                      ),
                      title: Text(
                        chapter.title,
                        style: const TextStyle(color: Colors.white),
                      ),
                      subtitle: Text(
                        'Chapter ${chapter.chapterNumber}',
                        style: const TextStyle(color: Colors.white54),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: Colors.white54,
                      ),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => MangaReaderScreen(
                              source: _selected!.source,
                              chapter: chapter,
                            ),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

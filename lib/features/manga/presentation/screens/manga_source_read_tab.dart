import 'package:flutter/material.dart';

import '../../../../app/app_colors.dart';
import '../../data/manga_source_service.dart';
import '../../domain/manga_source.dart';
import '../../domain/manga_source_registry.dart';
import '../../domain/models/manga_source_models.dart';
import '../../domain/manga_title_matcher.dart';
import 'manga_reader_screen.dart';

class MangaSourceReadTab extends StatefulWidget {
  const MangaSourceReadTab({
    super.key,
    required this.mangaTitle,
  });

  final String mangaTitle;

  @override
  State<MangaSourceReadTab> createState() =>
      _MangaSourceReadTabState();
}

class _MangaSourceReadTabState extends State<MangaSourceReadTab> {
  final MangaSourceRegistry _registry =
      MangaSourceService.instance.registry;

  List<MangaSearchResult> _matches = [];
  MangaSearchResult? _selected;
  MangaSource? _selectedSource;

  bool _loading = true;
  String _error = '';
  List<String> _sourceErrors = [];

  Future<List<MangaChapter>>? _chaptersFuture;

  @override
  void initState() {
    super.initState();
    _searchManga();
  }

  Future<void> _searchManga() async {
    setState(() {
      _loading = true;
      _error = '';
      _matches = [];
      _sourceErrors = [];
      _selected = null;
      _selectedSource = null;
      _chaptersFuture = null;
    });

    String? extensionInitError;
    try {
      await MangaSourceService.instance.initialize();
    } catch (error) {
      extensionInitError = 'Extension initialization: $error';
    }

    if (!mounted) return;

    final outcomes = await _registry.searchAll(widget.mangaTitle);

    if (!mounted) return;

    final matches = <MangaSearchResult>[];
    final errors = <String>[
      if (extensionInitError != null) extensionInitError,
    ];

    for (final outcome in outcomes) {
      matches.addAll(outcome.results);

      if (outcome.hasError) {
        errors.add('${outcome.source.name}: ${outcome.error}');
      }
    }

    setState(() {
      _matches = matches;
      _sourceErrors = errors;
      _loading = false;

      if (outcomes.isEmpty) {
        _error = 'No manga sources are currently registered.';
      } else if (matches.isEmpty && errors.isNotEmpty) {
        _error = 'All available manga sources failed to search.';
      } else if (matches.isEmpty) {
        _error = 'No matching manga was found.';
      }
    });

    // Automatically open chapters only for one exact title match.
    final exactMatch = findUniqueExactTitleMatch(
      widget.mangaTitle,
      matches,
    );

    if (exactMatch != null) {
      _selectMatch(exactMatch);
    }
  }

  void _selectMatch(MangaSearchResult match) {
    final source = _registry.getSource(match.sourceId);

    if (source == null) {
      setState(() {
        _error = 'The source for this manga is no longer available.';
      });
      return;
    }

    setState(() {
      _selected = match;
      _selectedSource = source;
      _error = '';
      _chaptersFuture = source.getChapters(match.id);
    });
  }

  Widget _cover(
    String? url, {
    double width = 46,
    double height = 62,
  }) {
    if (url == null || url.isEmpty) {
      return SizedBox(
        width: width,
        height: height,
        child: const Icon(
          Icons.menu_book_outlined,
          color: AppColors.secondary,
        ),
      );
    }

    return Image.network(
      url,
      width: width,
      height: height,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => SizedBox(
        width: width,
        height: height,
        child: const Icon(
          Icons.menu_book_outlined,
          color: AppColors.secondary,
        ),
      ),
    );
  }

  Widget _buildMatches() {
    if (_error.isNotEmpty && _matches.isEmpty) {
      return Expanded(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _error,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white60),
                ),
                if (_sourceErrors.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    _sourceErrors.join('\n'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.orangeAccent,
                      fontSize: 11,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: _searchManga,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Expanded(
      child: Column(
        children: [
          if (_sourceErrors.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              child: Text(
                'Some sources failed:\n${_sourceErrors.join('\n')}',
                style: const TextStyle(
                  color: Colors.orangeAccent,
                  fontSize: 11,
                ),
              ),
            ),
          Expanded(
            child: ListView.builder(
              itemCount: _matches.length,
              itemBuilder: (context, index) {
                final match = _matches[index];
                final source = _registry.getSource(match.sourceId);

                return ListTile(
                  leading: _cover(match.coverUrl),
                  title: Text(
                    match.title,
                    style: const TextStyle(color: Colors.white),
                  ),
                  subtitle: Text(
                    [
                      source?.name ?? match.sourceId,
                      if (match.status.isNotEmpty) match.status,
                    ].join(' • '),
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
          ),
        ],
      ),
    );
  }

  Widget _buildChapters() {
    final selected = _selected!;
    final source = _selectedSource!;

    return Column(
      children: [
        ListTile(
          leading: IconButton(
            onPressed: () {
              setState(() {
                _selected = null;
                _selectedSource = null;
                _chaptersFuture = null;
                _error = '';
              });
            },
            icon: const Icon(
              Icons.arrow_back,
              color: Colors.white,
            ),
          ),
          title: Text(
            selected.title,
            style: const TextStyle(color: Colors.white),
          ),
          subtitle: Text(
            '${source.name} chapters',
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
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'Could not load chapters from ${source.name}.\n'
                      '${snapshot.error}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white60),
                    ),
                  ),
                );
              }

              final chapters = snapshot.data ?? [];

              if (chapters.isEmpty) {
                return const Center(
                  child: Text(
                    'This source returned no chapters.',
                    textAlign: TextAlign.center,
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
                            source: source,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(
          color: AppColors.secondary,
        ),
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
                onPressed: _loading ? null : _searchManga,
                icon: const Icon(
                  Icons.refresh,
                  color: AppColors.secondary,
                ),
              ),
            ],
          ),
        ),
        if (_selected == null)
          _buildMatches()
        else
          Expanded(child: _buildChapters()),
      ],
    );
  }
}

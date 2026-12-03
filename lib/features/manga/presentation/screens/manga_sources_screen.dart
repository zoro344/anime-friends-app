import 'package:flutter/material.dart';

import '../../../../app/app_colors.dart';
import '../../data/manga_source_service.dart';
import '../../domain/manga_source.dart';
import '../../domain/manga_source_registry.dart';
import '../../domain/models/manga_source_models.dart';
import 'manga_reader_screen.dart';
import 'manga_chapter_webview_screen.dart';

class MangaSourcesScreen extends StatefulWidget {
  const MangaSourcesScreen({super.key});

  @override
  State<MangaSourcesScreen> createState() => _MangaSourcesScreenState();
}

class _MangaSourcesScreenState extends State<MangaSourcesScreen> {
  final MangaSourceRegistry _registry =
      MangaSourceService.instance.registry;

  final TextEditingController _searchController =
      TextEditingController();

  List<MangaSearchResult> _results = [];
  MangaSearchResult? _selected;
  MangaSource? _selectedSource;

  bool _searching = false;
  String _error = '';
  List<String> _sourceErrors = [];

  Future<List<MangaChapter>>? _chaptersFuture;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _searchController.text.trim();

    if (query.isEmpty) {
      setState(() {
        _error = 'Enter a manga title to search.';
        _results = [];
        _sourceErrors = [];
        _selected = null;
        _selectedSource = null;
        _chaptersFuture = null;
      });
      return;
    }

    setState(() {
      _searching = true;
      _error = '';
      _sourceErrors = [];
      _results = [];
      _selected = null;
      _selectedSource = null;
      _chaptersFuture = null;
    });

    final outcomes = await _registry.searchAll(query);

    if (!mounted) return;

    final results = <MangaSearchResult>[];
    final errors = <String>[];

    for (final outcome in outcomes) {
      results.addAll(outcome.results);

      if (outcome.hasError) {
        errors.add(
          '${outcome.source.name}: ${outcome.error}',
        );
      }
    }

    setState(() {
      _results = results;
      _sourceErrors = errors;
      _searching = false;

      if (outcomes.isEmpty) {
        _error = 'No manga sources are currently registered.';
      } else if (results.isEmpty && errors.isNotEmpty) {
        _error = 'All available manga sources failed to search.';
      } else if (results.isEmpty) {
        _error = 'No matching manga was found.';
      }
    });
  }

  void _selectManga(MangaSearchResult manga) {
    final source = _registry.getSource(manga.sourceId);

    if (source == null) {
      setState(() {
        _error = 'The source for this manga is no longer available.';
      });
      return;
    }

    setState(() {
      _selected = manga;
      _selectedSource = source;
      _error = '';
      _chaptersFuture = source.getChapters(manga.id);
    });
  }

  Widget _cover(
    String? url, {
    double width = 64,
    double height = 88,
  }) {
    if (url == null || url.isEmpty) {
      return Container(
        width: width,
        height: height,
        color: AppColors.background,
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
      errorBuilder: (_, __, ___) => Container(
        width: width,
        height: height,
        color: AppColors.background,
        child: const Icon(
          Icons.menu_book_outlined,
          color: AppColors.secondary,
        ),
      ),
    );
  }


  Widget _buildSearchResults() {
    if (_searching) {
      return const Center(
        child: CircularProgressIndicator(
          color: AppColors.secondary,
        ),
      );
    }

    if (_error.isNotEmpty && _results.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white60),
          ),
        ),
      );
    }

    if (_results.isEmpty) {
      return const Center(
        child: Text(
          'Search manga across available sources.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white54),
        ),
      );
    }

    return Column(
      children: [
        if (_sourceErrors.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            color: AppColors.surface,
            child: Text(
              'Some sources could not be searched:\n'
              '${_sourceErrors.join('\n')}',
              style: const TextStyle(
                color: Colors.orangeAccent,
                fontSize: 11,
              ),
            ),
          ),
        Expanded(
          child: ListView.separated(
            itemCount: _results.length,
            separatorBuilder: (_, __) =>
                const Divider(color: Colors.white12, height: 1),
            itemBuilder: (context, index) {
              final manga = _results[index];
              final source = _registry.getSource(manga.sourceId);

              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 6,
                ),
                leading: _cover(manga.coverUrl),
                title: Text(
                  manga.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  [
                    source?.name ?? manga.sourceId,
                    if (manga.status.isNotEmpty) manga.status,
                    if (manga.description.isNotEmpty)
                      manga.description.replaceAll(
                        RegExp(r'\s+'),
                        ' ',
                      ),
                  ].join(' • '),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 12,
                  ),
                ),
                trailing: const Icon(
                  Icons.chevron_right,
                  color: Colors.white54,
                ),
                onTap: () => _selectManga(manga),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildChapters() {
    final selected = _selected!;
    final source = _selectedSource!;

    return Column(
      children: [
        ListTile(
          leading: IconButton(
            tooltip: 'Back to search results',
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
                    'No chapters were returned by this source.',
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
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: Colors.white,
        title: const Text('Manga Sources'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Test chapter WebViews',
            icon: const Icon(Icons.web_outlined),
            onSelected: (sourceId) {
              final String title;
              final String url;

              switch (sourceId) {
                case 'mangafire':
                  title = 'MangaFire WebView test';
                  url =
                      'https://mangafire.to/title/9yq2x-shadow-slave/chapter/50vpyqw';
                  break;
                case 'comix':
                  title = 'Comix WebView test';
                  url =
                      'https://comix.to/title/d70g-sss-class-revival-hunter/1649641-chapter-1';
                  break;
                default:
                  return;
              }

              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MangaChapterWebViewScreen(
                    title: title,
                    url: url,
                    sourceId: sourceId,
                  ),
                ),
              );
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'mangafire',
                child: Text('Test MangaFire chapter'),
              ),
              PopupMenuItem(
                value: 'comix',
                child: Text('Test Comix chapter'),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Search manga titles',
                      hintStyle: const TextStyle(color: Colors.white38),
                      prefixIcon: const Icon(
                        Icons.search,
                        color: AppColors.secondary,
                      ),
                      filled: true,
                      fillColor: AppColors.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Search all available sources',
                  onPressed: _searching ? null : _search,
                  icon: const Icon(Icons.search),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Search across registered manga sources',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const Divider(color: Colors.white12, height: 1),
          Expanded(
            child: _selected == null
                ? _buildSearchResults()
                : _buildChapters(),
          ),
        ],
      ),
    );
  }
}

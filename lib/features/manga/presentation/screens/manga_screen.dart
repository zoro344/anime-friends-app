import 'dart:async';

import 'package:flutter/material.dart';
import '../../../../app/app_colors.dart';

import '../../../../core/models/manga_item.dart';
import '../../../../core/services/mal_manga_service.dart';
import '../../../../core/state/app_state_scope.dart';
import '../../../anime/presentation/widgets/anime_reviews_section.dart';

const _purple = AppColors.primary;
const _blue = AppColors.secondary;
const _orange = Color(0xFFFFB45E);
const _background = AppColors.background;
const _surface = AppColors.surface;
const _teal = AppColors.secondary;

class MangaScreen extends StatefulWidget {
  const MangaScreen({super.key});

  @override
  State<MangaScreen> createState() => _MangaScreenState();
}

class _MangaScreenState extends State<MangaScreen> {
  final MalMangaService _mal = MalMangaService();
  final TextEditingController _searchController = TextEditingController();

  Timer? _searchTimer;
  List<MangaItem> _popular = [];
  List<MangaItem> _searchResults = [];
  List<MangaItem> _topRanked = [];
  bool _loadingTopRanked = false;
  String _topRankedError = '';
  int _selectedMangaCategory = 0;

  static const _mangaCategories = ['Popular', 'Top ranked'];

  bool _loadingPopular = true;
  bool _loadingSearch = false;
  String _error = '';
  String _searchError = '';

  @override
  void initState() {
    super.initState();
    _loadPopular();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    _mal.dispose();
    super.dispose();
  }

  Future<void> _loadPopular() async {
    setState(() {
      _loadingPopular = true;
      _error = '';
    });

    try {
      final results = await _mal.getPopularManga();
      if (!mounted) return;

      setState(() {
        _popular = results;
        _loadingPopular = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = _cleanError(error);
        _loadingPopular = false;
      });
    }
  }

  Future<void> _loadTopRanked() async {
    setState(() {
      _loadingTopRanked = true;
      _topRankedError = '';
    });

    try {
      final results = await _mal.getTopRankedManga();
      if (!mounted || _selectedMangaCategory != 1) return;

      setState(() {
        _topRanked = results;
        _loadingTopRanked = false;
      });
    } catch (error) {
      if (!mounted || _selectedMangaCategory != 1) return;

      setState(() {
        _topRankedError = _cleanError(error);
        _loadingTopRanked = false;
      });
    }
  }

  Widget _mangaCategorySelector() {
    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _mangaCategories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final selected = _selectedMangaCategory == index;

          return ChoiceChip(
            label: Text(_mangaCategories[index]),
            selected: selected,
            onSelected: (_) {
              setState(() => _selectedMangaCategory = index);
              if (index == 1) _loadTopRanked();
            },
            selectedColor: _purple.withValues(alpha: 0.25),
            backgroundColor: _surface,
            labelStyle: TextStyle(
              color: selected ? _purple : Colors.white70,
              fontWeight: FontWeight.w600,
            ),
            side: BorderSide(
              color: selected ? _purple : Colors.white12,
            ),
          );
        },
      ),
    );
  }

  void _onSearchChanged(String value) {
    _searchTimer?.cancel();

    if (value.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _searchError = '';
        _loadingSearch = false;
      });
      return;
    }

    _searchTimer = Timer(
      const Duration(milliseconds: 550),
      () => _searchManga(value.trim()),
    );
  }

  Future<void> _searchManga(String query) async {
    setState(() {
      _loadingSearch = true;
      _searchError = '';
    });

    try {
      final results = await _mal.searchManga(query);
      if (!mounted || _searchController.text.trim() != query) return;

      setState(() {
        _searchResults = results;
        _loadingSearch = false;
      });
    } catch (error) {
      if (!mounted || _searchController.text.trim() != query) return;

      setState(() {
        _searchError = _cleanError(error);
        _loadingSearch = false;
      });
    }
  }

  String _cleanError(Object error) {
    return error.toString().replaceFirst('Exception: ', '');
  }

  Future<void> _addToLibrary(MangaItem manga) async {
    final state = AppStateScope.of(context);
    final success = await state.addMangaToLibrary(manga);

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? '${manga.name} added to your manga library.'
              : state.mangaError,
        ),
      ),
    );

    setState(() {});
  }

  Future<void> _openDetails(MangaItem manga) async {
    MangaItem details = manga;
    final malId = int.tryParse(manga.id);

    if (malId != null) {
      try {
        details = await _mal.getMangaDetails(malId);
      } catch (_) {
        // Use the list information if details cannot be loaded.
      }
    }

    if (!mounted) return;

    final state = AppStateScope.of(context);
    final alreadySaved = state.mangaLibraryEntries.any(
      (entry) => '${entry['manga_id']}' == details.id,
    );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _MangaPoster(
                        manga: details,
                        width: 112,
                        height: 154,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              details.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 9),
                            _InfoChip(
                              icon: Icons.star_rounded,
                              label: details.score,
                              color: _orange,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              [
                                details.type,
                                '${details.chapters} chapters',
                                '${details.volumes} volumes',
                                details.status,
                              ].where((value) => value.isNotEmpty).join(' • '),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                            if (details.year.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                details.year,
                                style: const TextStyle(
                                  color: _blue,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'Synopsis',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    details.description,
                    style: const TextStyle(
                      color: Colors.white70,
                      height: 1.5,
                    ),
                  ),
                  if (int.tryParse(details.id) != null) ...[
                    const SizedBox(height: 24),
                    AnimeReviewsSection(
                      key: ValueKey('manga-reviews-${details.id}'),
                      animeId: int.parse(details.id),
                      isManga: true,
                      isAuthenticated: state.isAuthenticated,
                      currentUserId: state.userId,
                    ),
                  ],
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _purple,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: alreadySaved
                          ? null
                          : () {
                              Navigator.pop(sheetContext);
                              _addToLibrary(details);
                            },
                      icon: Icon(
                        alreadySaved
                            ? Icons.check
                            : Icons.bookmark_add_outlined,
                      ),
                      label: Text(
                        alreadySaved
                            ? 'Already in your library'
                            : 'Add to manga library',
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Manga information provided by MyAnimeList.',
                    style: TextStyle(
                      color: Colors.white38,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _sectionTitle(String title, Color color) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 21,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(5),
          ),
        ),
        const SizedBox(width: 9),
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final searchActive = _searchController.text.trim().isNotEmpty;
    final savedIds = state.mangaLibraryEntries
        .map((entry) => '${entry['manga_id']}')
        .toSet();

    return Container(
      color: _background,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          const Text(
            'Manga Universe',
            style: TextStyle(
              color: Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'Discover your next favourite story.',
            style: TextStyle(color: Colors.white60),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Search manga titles...',
              hintStyle: const TextStyle(color: Colors.white54),
              prefixIcon: const Icon(Icons.search, color: _purple),
              suffixIcon: IconButton(
                onPressed: () {
                  _searchController.clear();
                  _onSearchChanged('');
                  setState(() {});
                },
                icon: const Icon(
                  Icons.close,
                  color: Colors.white54,
                ),
              ),
              filled: true,
              fillColor: _surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (!searchActive &&
            _selectedMangaCategory == 0 &&
            !_loadingPopular &&
            _error.isEmpty &&
            _popular.isNotEmpty) ...[
            _featuredMangaCard(
              _popular.first,
              onTap: () => _openDetails(_popular.first),
            ),
            const SizedBox(height: 20),
          ],
          if (searchActive) ...[
            _sectionTitle('Search results', _blue),
            const SizedBox(height: 12),
            if (_loadingSearch)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(color: _purple),
                ),
              )
            else if (_searchError.isNotEmpty)
              _ErrorPanel(
                message: _searchError,
                onRetry: () => _searchManga(
                  _searchController.text.trim(),
                ),
              )
            else if (_searchResults.isEmpty)
              const _EmptyPanel(
                icon: Icons.search_off,
                title: 'No results yet',
                message: 'Try another title or spelling.',
              )
            else
              _MangaGrid(
                manga: _searchResults,
                savedIds: savedIds,
                onTap: _openDetails,
                onAdd: _addToLibrary,
              ),
          ] else ...[
                    _mangaCategorySelector(),
                    const SizedBox(height: 16),
                    _sectionTitle(
                      _mangaCategories[_selectedMangaCategory] == 'Popular'
                          ? 'Popular manga'
                          : 'Top ranked manga',
                      _teal,
                    ),
                    const SizedBox(height: 12),
                    if (_selectedMangaCategory == 0 && _loadingPopular)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: CircularProgressIndicator(color: _purple),
                        ),
                      )
                    else if (_selectedMangaCategory == 0 && _error.isNotEmpty)
                      _ErrorPanel(
                        message: _error,
                        onRetry: _loadPopular,
                      )
                    else if (_selectedMangaCategory == 1 && _loadingTopRanked)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: CircularProgressIndicator(color: _purple),
                        ),
                      )
                    else if (_selectedMangaCategory == 1 &&
                        _topRankedError.isNotEmpty)
                      _ErrorPanel(
                        message: _topRankedError,
                        onRetry: _loadTopRanked,
                      )
                    else if ((_selectedMangaCategory == 0
                            ? _popular
                            : _topRanked).isEmpty)
                      const _EmptyPanel(
                        icon: Icons.menu_book_outlined,
                        title: 'No manga available',
                        message: 'MyAnimeList did not return manga for this category.',
                      )
                    else
                      _MangaGrid(
                        manga: _selectedMangaCategory == 0
                            ? _popular
                            : _topRanked,
                        savedIds: savedIds,
                        onTap: _openDetails,
                        onAdd: _addToLibrary,
                      ),
                  ],
        ],
      ),
    );
  }

  Widget _featuredMangaCard(
    MangaItem manga, {
    required VoidCallback onTap,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Material(
        color: _surface,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 210,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (manga.coverUrl.isNotEmpty)
                  Image.network(
                    manga.coverUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const ColoredBox(
                      color: _surface,
                    ),
                  )
                else
                  const ColoredBox(color: _surface),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerRight,
                      end: Alignment.centerLeft,
                      colors: [
                        Color(0xCC090909),
                        Color(0x99090909),
                        Color(0x33090909),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      const Text(
                        'FEATURED MANGA',
                        style: TextStyle(
                          color: _teal,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        manga.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 23,
                          fontWeight: FontWeight.w900,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (manga.score.isNotEmpty && manga.score != '—')
                            _MangaInfoChip(
                              icon: Icons.star_rounded,
                              label: manga.score,
                              color: _orange,
                            ),
                          if (manga.type.isNotEmpty)
                            _MangaInfoChip(
                              icon: Icons.menu_book_rounded,
                              label: manga.type.toUpperCase(),
                              color: _blue,
                            ),
                          if (manga.year.isNotEmpty)
                            _MangaInfoChip(
                              icon: Icons.calendar_today,
                              label: manga.year,
                              color: _purple,
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Row(
                        children: [
                          Icon(
                            Icons.menu_book_rounded,
                            color: Colors.white,
                            size: 19,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'View details',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MangaInfoChip extends StatelessWidget {
  const _MangaInfoChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}


class _MangaGrid extends StatelessWidget {
  const _MangaGrid({
    required this.manga,
    required this.savedIds,
    required this.onTap,
    required this.onAdd,
  });

  final List<MangaItem> manga;
  final Set<String> savedIds;
  final ValueChanged<MangaItem> onTap;
  final ValueChanged<MangaItem> onAdd;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: manga.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 14,
        childAspectRatio: 0.58,
      ),
      itemBuilder: (context, index) {
        final item = manga[index];

        return _MangaGridCard(
          manga: item,
          saved: savedIds.contains(item.id),
          onTap: () => onTap(item),
          onAdd: () => onAdd(item),
        );
      },
    );
  }
}

class _MangaGridCard extends StatelessWidget {
  const _MangaGridCard({
    required this.manga,
    required this.saved,
    required this.onTap,
    required this.onAdd,
  });

  final MangaItem manga;
  final bool saved;
  final VoidCallback onTap;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final metadata = [
      if (manga.type.isNotEmpty) manga.type.toUpperCase(),
      if (manga.year.isNotEmpty) manga.year,
      if (manga.chapters != 'Unknown') '${manga.chapters} ch.',
    ].join(' • ');

    return Material(
      color: _surface,
      borderRadius: BorderRadius.circular(17),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
            borderRadius: BorderRadius.circular(17),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    manga.coverUrl.isEmpty
                        ? const ColoredBox(
                            color: AppColors.surfaceElevated,
                            child: Center(
                              child: Icon(
                                Icons.menu_book_outlined,
                                color: Colors.white54,
                                size: 38,
                              ),
                            ),
                          )
                        : Image.network(
                            manga.coverUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const ColoredBox(
                              color: AppColors.surfaceElevated,
                              child: Center(
                                child: Icon(
                                  Icons.broken_image_outlined,
                                  color: Colors.white54,
                                  size: 32,
                                ),
                              ),
                            ),
                          ),
                    Positioned(
                      left: 8,
                      top: 8,
                      child: _MangaInfoChip(
                        icon: Icons.star_rounded,
                        label: manga.score,
                        color: _orange,
                      ),
                    ),
                    Positioned(
                      right: 7,
                      top: 7,
                      child: Material(
                        color: Colors.black.withValues(alpha: 0.62),
                        shape: const CircleBorder(),
                        child: IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: saved ? 'Already saved' : 'Add to library',
                          onPressed: saved ? null : onAdd,
                          icon: Icon(
                            saved
                                ? Icons.bookmark
                                : Icons.bookmark_add_outlined,
                            color: saved ? _orange : Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                    const Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 54,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Color(0xAA090909),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      manga.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      metadata.isEmpty ? 'Manga' : metadata,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MangaPoster extends StatelessWidget {
  const _MangaPoster({
    required this.manga,
    required this.width,
    required this.height,
  });

  final MangaItem manga;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(11),
      ),
      clipBehavior: Clip.antiAlias,
      child: manga.coverUrl.isEmpty
          ? const Icon(
              Icons.menu_book_outlined,
              color: Colors.white54,
              size: 30,
            )
          : Image.network(
              manga.coverUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Icon(
                Icons.broken_image_outlined,
                color: Colors.white54,
              ),
            ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 7,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(icon, color: _purple, size: 30),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white60,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.redAccent.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.cloud_off_outlined,
            color: Colors.redAccent,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: onRetry,
            child: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}

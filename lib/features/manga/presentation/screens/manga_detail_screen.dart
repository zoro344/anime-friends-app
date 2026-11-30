import 'package:flutter/material.dart';
import 'manga_source_read_tab.dart';
import '../../../../app/app_colors.dart';
import '../../../../core/models/manga_item.dart';
import '../../../../core/state/app_state_scope.dart';
import '../../../anime/presentation/widgets/anime_reviews_section.dart';

class MangaDetailScreen extends StatelessWidget {
  const MangaDetailScreen({
    super.key,
    required this.manga,
    required this.onAddToLibrary,
  });

  final MangaItem manga;
  final Future<void> Function(MangaItem) onAddToLibrary;

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final saved = state.mangaLibraryEntries.any(
      (entry) => '${entry['manga_id']}' == manga.id,
    );

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          foregroundColor: Colors.white,
          title: Text(
            manga.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          bottom: const TabBar(
            indicatorColor: AppColors.secondary,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white54,
            tabs: [
              Tab(text: 'Details'),
              Tab(text: 'Read'),
              Tab(text: 'Comments'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _details(context, saved),
            _readTab(context),
            _commentsTab(state),
          ],
        ),
      ),
    );
  }

  Widget _details(BuildContext context, bool saved) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: manga.coverUrl.isEmpty
                  ? Container(
                      width: 116,
                      height: 164,
                      color: AppColors.surfaceElevated,
                      child: const Icon(
                        Icons.menu_book_rounded,
                        color: Colors.white54,
                        size: 42,
                      ),
                    )
                  : Image.network(
                      manga.coverUrl,
                      width: 116,
                      height: 164,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 116,
                        height: 164,
                        color: AppColors.surfaceElevated,
                        child: const Icon(Icons.broken_image_outlined),
                      ),
                    ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    manga.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '★ ${manga.score}',
                    style: const TextStyle(
                      color: AppColors.accentOrange,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    [
                      manga.type,
                      '${manga.chapters} chapters',
                      '${manga.volumes} volumes',
                      manga.status,
                      manga.year,
                    ].where((value) => value.isNotEmpty).join(' • '),
                    style: const TextStyle(
                      color: Colors.white70,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        const Text(
          'Genres',
          style: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          manga.genre.isEmpty ? 'Not available' : manga.genre,
          style: const TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 20),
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
          manga.description,
          style: const TextStyle(color: Colors.white70, height: 1.6),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: saved ? null : () => onAddToLibrary(manga),
          icon: Icon(saved ? Icons.check : Icons.bookmark_add_outlined),
          label: Text(
            saved ? 'Already in your library' : 'Add to manga library',
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Manga information provided by MyAnimeList.',
          style: TextStyle(color: Colors.white38, fontSize: 11),
        ),
      ],
    );
  }

  Widget _readTab(BuildContext context) {
    return MangaSourceReadTab(mangaTitle: manga.name);
  }

  Widget _commentsTab(dynamic state) {
    final id = int.tryParse(manga.id);
    if (id == null || id <= 0) {
      return const Center(
        child: Text(
          'Community comments are unavailable for this entry.',
          style: TextStyle(color: Colors.white60),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AnimeReviewsSection(
          key: ValueKey('manga-reviews-${manga.id}'),
          animeId: id,
          isManga: true,
          isAuthenticated: state.isAuthenticated,
          currentUserId: state.userId,
        ),
      ],
    );
  }
}

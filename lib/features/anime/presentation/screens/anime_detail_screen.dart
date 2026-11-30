import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../app/app_colors.dart';
import '../../../../core/models/anime_item.dart';
import '../../../../core/state/app_state_scope.dart';
import '../widgets/anime_reviews_section.dart';
import 'anime_watch_tab.dart';

class AnimeDetailScreen extends StatelessWidget {
  const AnimeDetailScreen({super.key, required this.anime});

  final AnimeItem anime;

  Future<void> _share() async {
    final text = [
      anime.name,
      if (anime.genre.isNotEmpty) 'Genres: ${anime.genre}',
      if (anime.score.isNotEmpty) 'MAL score: ${anime.score}',
      if (anime.url.isNotEmpty) anime.url,
      'Shared from Anime Friends',
    ].join('\n');

    await SharePlus.instance.share(
      ShareParams(text: text, subject: 'Check out ${anime.name}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          foregroundColor: Colors.white,
          title: Text(
            anime.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          bottom: const TabBar(
            indicatorColor: AppColors.secondary,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white54,
            tabs: [
              Tab(text: 'Details'),
              Tab(text: 'Watch'),
              Tab(text: 'Comments'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _details(context),
            _watchTab(),
            _commentsTab(state),
          ],
        ),
      ),
    );
  }

  Widget _details(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: anime.coverUrl.isEmpty
                  ? _posterPlaceholder()
                  : Image.network(
                      anime.coverUrl,
                      width: 116,
                      height: 164,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _posterPlaceholder(),
                    ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    anime.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '★ ${anime.score}',
                    style: const TextStyle(
                      color: AppColors.accentOrange,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    [
                      anime.type,
                      if (anime.episodes.isNotEmpty)
                        '${anime.episodes} episodes',
                      anime.status,
                      anime.season,
                      anime.year,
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
          anime.genre.isEmpty ? 'Not available' : anime.genre,
          style: const TextStyle(color: Colors.white70),
        ),
        if (anime.broadcastDay.isNotEmpty) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              const Icon(
                Icons.calendar_month,
                color: AppColors.secondary,
                size: 19,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  [
                    anime.broadcastDay,
                    anime.broadcastTime,
                  ].where((value) => value.isNotEmpty).join(' • '),
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ],
          ),
        ],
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
          anime.description,
          style: const TextStyle(color: Colors.white70, height: 1.6),
        ),
        const SizedBox(height: 22),
        FilledButton.icon(
          onPressed: _share,
          icon: const Icon(Icons.share_outlined),
          label: const Text('Share anime'),
        ),
        const SizedBox(height: 12),
        const Text(
          'Anime information provided by MyAnimeList.',
          style: TextStyle(color: Colors.white38, fontSize: 11),
        ),
      ],
    );
  }

  Widget _posterPlaceholder() {
    return Container(
      width: 116,
      height: 164,
      color: AppColors.surfaceElevated,
      child: const Icon(
        Icons.movie_outlined,
        color: Colors.white54,
        size: 42,
      ),
    );
  }

  Widget _watchTab() {
    return AnimeWatchTab(animeTitle: anime.name);
  }

  Widget _commentsTab(dynamic state) {
    final id = int.tryParse(anime.id);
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
          key: ValueKey('reviews-${anime.id}'),
          animeId: id,
          isAuthenticated: state.isAuthenticated,
          currentUserId: state.userId,
        ),
      ],
    );
  }
}

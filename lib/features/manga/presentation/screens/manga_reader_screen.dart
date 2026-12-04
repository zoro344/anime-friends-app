import 'package:flutter/material.dart';

import '../../../../app/app_colors.dart';
import '../../domain/manga_source.dart';
import '../../domain/models/manga_source_models.dart';

class MangaReaderScreen extends StatefulWidget {
  const MangaReaderScreen({
    super.key,
    required this.source,
    required this.chapter,
  });

  final MangaSource source;
  final MangaChapter chapter;

  @override
  State<MangaReaderScreen> createState() => _MangaReaderScreenState();
}

class _MangaReaderScreenState extends State<MangaReaderScreen> {
  late Future<List<MangaPage>> _pagesFuture;

  @override
  void initState() {
    super.initState();
    _loadPages();
  }

  void _loadPages() {
    _pagesFuture = widget.source.getPages(widget.chapter);
  }

  void _retry() {
    setState(_loadPages);
  }

  Widget _message(String message, {Widget? action}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white70,
                height: 1.5,
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: 16),
              action,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPage(MangaPage page) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.network(
          page.imageUrl,
          width: double.infinity,
          fit: BoxFit.fitWidth,
          headers: page.headers.isEmpty ? null : page.headers,
          filterQuality: FilterQuality.medium,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;

            final expected = progress.expectedTotalBytes;
            final value = expected == null
                ? null
                : progress.cumulativeBytesLoaded / expected;

            return SizedBox(
              width: double.infinity,
              height: 220,
              child: Center(
                child: SizedBox(
                  width: 140,
                  child: LinearProgressIndicator(
                    value: value,
                    color: AppColors.secondary,
                    backgroundColor: AppColors.surfaceElevated,
                  ),
                ),
              ),
            );
          },
          errorBuilder: (context, error, stackTrace) {
            return Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 180),
              color: AppColors.surface,
              padding: const EdgeInsets.all(20),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white54,
                    size: 34,
                  ),
                  SizedBox(height: 8),
                  Text(
                    'This page could not be loaded.',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            );
          },
        ),
        Container(
          height: 1,
          color: AppColors.divider,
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
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.chapter.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              widget.source.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
      body: FutureBuilder<List<MangaPage>>(
        future: _pagesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                color: AppColors.secondary,
              ),
            );
          }

          if (snapshot.hasError) {
            return _message(
              'Could not load this chapter from ${widget.source.name}.\n'
              '${snapshot.error}',
              action: TextButton.icon(
                onPressed: _retry,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            );
          }

          final pages = snapshot.data ?? [];

          if (pages.isEmpty) {
            return _message('This chapter has no readable pages.');
          }

          return ListView.builder(
            key: PageStorageKey(
              '${widget.source.id}-${widget.chapter.id}',
            ),
            padding: EdgeInsets.zero,
            itemCount: pages.length,
            itemBuilder: (context, index) => _buildPage(pages[index]),
          );
        },
      ),
    );
  }
}

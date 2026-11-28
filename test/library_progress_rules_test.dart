import 'package:flutter_test/flutter_test.dart';
import 'package:anime_friends/core/utils/library_progress_rules.dart';

void main() {
  group('Anime library status rules', () {
    test('reaching the episode total completes anime', () {
      expect(
        resolveAnimeLibraryStatus(
          currentStatus: 'watching',
          progress: 12,
          total: 12,
          progressChanged: true,
          totalChanged: false,
        ),
        'completed',
      );
    });

    test('increasing total after completion returns to watching', () {
      expect(
        resolveAnimeLibraryStatus(
          currentStatus: 'completed',
          progress: 12,
          total: 24,
          progressChanged: false,
          totalChanged: true,
        ),
        'watching',
      );
    });

    test('entering progress moves planned anime to watching', () {
      expect(
        resolveAnimeLibraryStatus(
          currentStatus: 'plan_to_watch',
          progress: 1,
          total: 12,
          progressChanged: true,
          totalChanged: false,
        ),
        'watching',
      );
    });
  });

  group('Manga library status rules', () {
    test('reaching chapter total completes manga', () {
      expect(
        resolveMangaLibraryStatus(
          currentStatus: 'reading',
          chaptersRead: 30,
          totalChapters: 30,
          volumesRead: 0,
          chaptersChanged: true,
          chapterTotalChanged: false,
          volumesChanged: false,
          volumeTotalChanged: false,
        ),
        'completed',
      );
    });

    test('reaching volume total completes manga', () {
      expect(
        resolveMangaLibraryStatus(
          currentStatus: 'reading',
          chaptersRead: 10,
          totalChapters: 30,
          volumesRead: 5,
          totalVolumes: 5,
          chaptersChanged: false,
          chapterTotalChanged: false,
          volumesChanged: true,
          volumeTotalChanged: false,
        ),
        'completed',
      );
    });

    test('chapter total completes manga even when volume total is not reached', () {
      expect(
        resolveMangaLibraryStatus(
          currentStatus: 'reading',
          chaptersRead: 30,
          totalChapters: 30,
          volumesRead: 3,
          totalVolumes: 5,
          chaptersChanged: true,
          chapterTotalChanged: false,
          volumesChanged: false,
          volumeTotalChanged: false,
        ),
        'completed',
      );
    });

    test('completed manga returns to reading if neither total is reached', () {
      expect(
        resolveMangaLibraryStatus(
          currentStatus: 'completed',
          chaptersRead: 20,
          totalChapters: 30,
          volumesRead: 3,
          totalVolumes: 5,
          chaptersChanged: false,
          chapterTotalChanged: true,
          volumesChanged: false,
          volumeTotalChanged: false,
        ),
        'reading',
      );
    });

    test('changing only totals does not start planned manga', () {
      expect(
        resolveMangaLibraryStatus(
          currentStatus: 'plan_to_read',
          chaptersRead: 0,
          totalChapters: 30,
          volumesRead: 0,
          totalVolumes: 5,
          chaptersChanged: false,
          chapterTotalChanged: true,
          volumesChanged: false,
          volumeTotalChanged: false,
        ),
        'plan_to_read',
      );
    });

    test('explicit manual status takes priority', () {
      expect(
        resolveMangaLibraryStatus(
          currentStatus: 'reading',
          requestedStatus: 'on_hold',
          chaptersRead: 30,
          totalChapters: 30,
          volumesRead: 5,
          totalVolumes: 5,
          chaptersChanged: true,
          chapterTotalChanged: false,
          volumesChanged: true,
          volumeTotalChanged: false,
        ),
        'on_hold',
      );
    });
  });
}

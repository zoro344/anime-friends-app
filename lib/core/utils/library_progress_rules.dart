String? resolveAnimeLibraryStatus({
  required String? currentStatus,
  String? requestedStatus,
  required int progress,
  int? total,
  required bool progressChanged,
  required bool totalChanged,
}) {
  if (requestedStatus != null) return requestedStatus;

  if (!progressChanged && !totalChanged) return currentStatus;

  if (total != null && progress >= total) {
    return 'completed';
  }

  if (currentStatus == 'completed' &&
      total != null &&
      progress < total) {
    return 'watching';
  }

  if (currentStatus == 'plan_to_watch' && progressChanged) {
    return 'watching';
  }

  return currentStatus;
}

String? resolveMangaLibraryStatus({
  required String? currentStatus,
  String? requestedStatus,
  required int chaptersRead,
  int? totalChapters,
  required int volumesRead,
  int? totalVolumes,
  required bool chaptersChanged,
  required bool chapterTotalChanged,
  required bool volumesChanged,
  required bool volumeTotalChanged,
}) {
  if (requestedStatus != null) return requestedStatus;

  final hasChanged = chaptersChanged ||
      chapterTotalChanged ||
      volumesChanged ||
      volumeTotalChanged;

  if (!hasChanged) return currentStatus;

  final reachedChapterTotal = totalChapters != null &&
      chaptersRead >= totalChapters;

  final reachedVolumeTotal = totalVolumes != null &&
      volumesRead >= totalVolumes;

  final hasKnownTotal =
      totalChapters != null || totalVolumes != null;

  if (reachedChapterTotal || reachedVolumeTotal) {
    return 'completed';
  }

  if (currentStatus == 'completed' && hasKnownTotal) {
    return 'reading';
  }

  if (currentStatus == 'plan_to_read' &&
      (chaptersChanged || volumesChanged)) {
    return 'reading';
  }

  return currentStatus;
}

import '../../../core/services/supabase_service.dart';

class AnimeReviewService {
  String _table(bool isManga) =>
      isManga ? 'manga_reviews' : 'anime_reviews';

  String _idColumn(bool isManga) =>
      isManga ? 'manga_id' : 'anime_id';

  Future<List<Map<String, dynamic>>> getReviews(
    int titleId, {
    bool isManga = false,
  }) async {
    final table = _table(isManga);
    final idColumn = _idColumn(isManga);

    final rows = await SupabaseService.client
        .from(table)
        .select(
          'id, $idColumn, user_id, rating, review_text, '
          'created_at, updated_at, '
          'profiles!${table}_user_id_fkey('
          'username, display_name, avatar_url)',
        )
        .eq(idColumn, titleId)
        .order('created_at', ascending: false);

    return rows
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<void> addReview({
    required int titleId,
    required int rating,
    required String reviewText,
    bool isManga = false,
  }) async {
    await SupabaseService.client.from(_table(isManga)).insert({
      _idColumn(isManga): titleId,
      'rating': rating,
      'review_text': reviewText.trim(),
    });
  }

  Future<void> updateReview({
    required String reviewId,
    required String userId,
    required int rating,
    required String reviewText,
    bool isManga = false,
  }) async {
    await SupabaseService.client
        .from(_table(isManga))
        .update({
          'rating': rating,
          'review_text': reviewText.trim(),
        })
        .eq('id', reviewId)
        .eq('user_id', userId);
  }

  Future<void> deleteReview({
    required String reviewId,
    required String userId,
    bool isManga = false,
  }) async {
    await SupabaseService.client
        .from(_table(isManga))
        .delete()
        .eq('id', reviewId)
        .eq('user_id', userId);
  }
}

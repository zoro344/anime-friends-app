import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_service.dart';

class AniListChallenge {
  const AniListChallenge({
    required this.challengeLine,
    required this.expiresAt,
  });

  final String challengeLine;
  final DateTime expiresAt;
}

class AniListVerificationResult {
  const AniListVerificationResult({
    required this.username,
    required this.providerUserId,
  });

  final String username;
  final String providerUserId;
}

class ProviderLinkService {
  ProviderLinkService._();

  static bool get _isSignedIn =>
      SupabaseService.isInitialized &&
      SupabaseService.currentUser != null;

  static Future<AniListChallenge> createAniListChallenge() async {
    if (!_isSignedIn) {
      throw StateError('Sign in before connecting AniList.');
    }

    final FunctionResponse response =
        await SupabaseService.client.functions.invoke(
      'provider-link-anilist-challenge',
      body: const <String, dynamic>{},
    );

    final data = response.data;
    if (data is! Map ||
        data['provider'] != 'anilist' ||
        data['challenge_line'] is! String ||
        data['expires_at'] is! String) {
      throw StateError('The AniList challenge response is invalid.');
    }

    final line = data['challenge_line'] as String;
    final expiresAt = DateTime.tryParse(data['expires_at'] as String);

    if (!RegExp(
      r'^Anime Friends verification: AFV1_[A-Za-z0-9_-]{32}$',
    ).hasMatch(line) ||
        expiresAt == null ||
        !expiresAt.isAfter(DateTime.now())) {
      throw StateError('The AniList challenge is invalid or expired.');
    }

    return AniListChallenge(
      challengeLine: line,
      expiresAt: expiresAt,
    );
  }

  static Future<AniListVerificationResult> verifyAniListProfile(
    String username,
  ) async {
    if (!_isSignedIn) {
      throw StateError('Sign in before verifying AniList.');
    }

    final cleanUsername = username.trim();
    if (cleanUsername.isEmpty ||
        cleanUsername.length > 64 ||
        cleanUsername.contains(RegExp(r'[\x00-\x1F\x7F]'))) {
      throw ArgumentError.value(
        username,
        'username',
        'Enter a valid AniList username.',
      );
    }

    final FunctionResponse response =
        await SupabaseService.client.functions.invoke(
      'provider-link-anilist-verify',
      body: {'username': cleanUsername},
    );

    final data = response.data;
    if (data is! Map ||
        data['success'] != true ||
        data['provider'] != 'anilist' ||
        data['username'] is! String ||
        data['provider_user_id'] is! String) {
      throw StateError('AniList verification returned an invalid response.');
    }

    return AniListVerificationResult(
      username: data['username'] as String,
      providerUserId: data['provider_user_id'] as String,
    );
  }
}

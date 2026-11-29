import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:firebase_messaging/firebase_messaging.dart' show AuthorizationStatus;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:socket_io_client/socket_io_client.dart' as socket_io;

import '../models/anime_item.dart';
import '../models/manga_item.dart';
import '../models/conversation.dart';
import '../models/post.dart';
import '../models/post_comment.dart';
import '../models/watch_room.dart';
import '../network/api_client.dart';
import '../services/supabase_service.dart';
import '../services/fcm_service.dart';
import '../services/anime_news_service.dart';
import '../utils/library_progress_rules.dart';

class AppState extends ChangeNotifier {
  AppState({
    AnimeFriendsApi? api,
    AnimeNewsService? newsService,
  })  : api = api ?? AnimeFriendsApi(),
        _newsService = newsService ?? AnimeNewsService();

  final AnimeFriendsApi api;
  final AnimeNewsService _newsService;
  StreamSubscription<String>? _fcmTokenSubscription;
  StreamSubscription<dynamic>? _authStateSubscription;
  bool _googleSignInPending = false;
  Future<void>? _fcmRegistrationTask;
  String _registeredFcmToken = '';
  int _newsRequestGeneration = 0;
  int _notificationNewsRequestGeneration = 0;
  int _notificationRequestGeneration = 0;
  socket_io.Socket? _socket;
  dynamic _socialChannel;
  String _socialRealtimeUserId = '';
  bool _socialRefreshRunning = false;
  bool _socialRefreshPending = false;
  Timer? _socialRefreshTimer;
  String realtimeError = '';
  int chatEventRevision = 0;
  int roomChatRevision = 0;
  final List<Map<String, dynamic>> roomChatMessages = [];
  String activeRoomId = '';
  String roomChatError = '';

  bool isInitializing = true;
  bool isAuthenticated = false;
  bool isBusy = false;
  bool needsProfileRecovery = false;
  bool isProfileComplete = true;
  String authError = '';
  String authMessage = '';
  String feedError = '';
  String animeError = '';
  String mangaError = '';
  String roomError = '';

  String userId = '';
  String username = 'Anime Friend';
  String displayName = '';
  String handle = '@animefriend';
  String bio = '';
  String? avatarUrl;

  final List<Post> _posts = [];
  List<Post> get posts => List.unmodifiable(_posts);

  final Map<String, List<PostComment>> _commentsByPost = {};
  String commentError = '';

  List<PostComment> commentsForPost(String postId) =>
      List.unmodifiable(_commentsByPost[postId] ?? []);

  final List<AnimeItem> _anime = [];
  int _animeSearchGeneration = 0;
  List<AnimeItem> get anime => List.unmodifiable(_anime);

  final Set<String> _watchlist = {};
  final Map<String, String> _libraryIdsByTitle = {};
  final Map<String, Map<String, dynamic>> _animeLibraryEntriesById = {};
  final Map<String, Map<String, dynamic>> _mangaLibraryEntriesById = {};

  Set<String> get watchlist => Set.unmodifiable(_watchlist);

  List<Map<String, dynamic>> get animeLibraryEntries =>
      _animeLibraryEntriesById.values
          .map((entry) => Map<String, dynamic>.unmodifiable(entry))
          .toList(growable: false);

  List<Map<String, dynamic>> get mangaLibraryEntries =>
      _mangaLibraryEntriesById.values
          .map((entry) => Map<String, dynamic>.unmodifiable(entry))
          .toList(growable: false);

  final List<WatchRoom> _rooms = [];
  List<WatchRoom> get rooms => List.unmodifiable(_rooms);

  final List<Conversation> _conversations = [];
  List<Conversation> get conversations => List.unmodifiable(_conversations);

  final List<Map<String, dynamic>> _friends = [];
  final List<Map<String, dynamic>> _friendRequests = [];
  List<Map<String, dynamic>> get friendRequests => List.unmodifiable(_friendRequests);
  String friendError = '';
  final List<Map<String, dynamic>> _newsItems = [];
  final List<Map<String, dynamic>> _notifications = [];
  List<Map<String, dynamic>> get notifications =>
      List.unmodifiable(_notifications);

  bool notificationsLoading = false;
  String notificationError = '';

  int get unreadNotificationCount => _notifications.where((item) {
        final type = item['type'];
        return (type == 'friend_request' || type == 'friend_accepted') &&
            item['readAt'] == null;
      }).length;

  bool newsLoading = false;

  final List<Map<String, dynamic>> _notificationNewsItems = [];
  List<Map<String, dynamic>> get notificationNewsItems =>
      List.unmodifiable(_notificationNewsItems);

  bool notificationNewsLoading = false;
  String notificationNewsError = '';

  int get unreadMessageCount =>
      _conversations.fold(0, (total, chat) => total + chat.unreadCount);

  bool get hasUnreadActivity =>
      unreadNotificationCount > 0 || unreadMessageCount > 0;
  List<Map<String, dynamic>> get newsItems => List.unmodifiable(_newsItems);
  String newsError = '';
  List<Map<String, dynamic>> get friends => List.unmodifiable(_friends);
  int get friendCount => _friends.length;

  int get postCount => _posts.where((post) => post.user == username).length;
  int get animeCount => _watchlist.length;
  String get backendUrl => api.baseUrl;
  bool get isBackendConfigured => api.isConfigured;



  Future<void> _stopSocialRealtime() async {
    _socialRefreshTimer?.cancel();
    _socialRefreshTimer = null;
    final channel = _socialChannel;
    _socialChannel = null;
    _socialRealtimeUserId = '';

    if (channel != null && SupabaseService.isInitialized) {
      try {
        await SupabaseService.client.removeChannel(channel);
      } catch (error) {
        debugPrint('Could not remove social realtime channel: $error');
      }
    }
  }

  void _startSocialRefreshTimer() {
    _socialRefreshTimer ??= Timer.periodic(
      const Duration(seconds: 10),
      (_) => unawaited(_refreshSocialData()),
    );
  }

  Future<void> _startSocialRealtime() async {
    if (!SupabaseService.isInitialized || userId.isEmpty) return;

    if (_socialChannel != null && _socialRealtimeUserId == userId) {
      _startSocialRefreshTimer();
      return;
    }

    await _stopSocialRealtime();

    final currentId = userId;
    final channel = SupabaseService.client.channel('social-$currentId');

    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'friend_requests',
          callback: (_) => unawaited(_refreshSocialData()),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          callback: (_) => unawaited(_refreshSocialData()),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'conversations',
          callback: (_) => unawaited(_refreshSocialData()),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          callback: (_) => unawaited(_refreshSocialData()),
        )
        .subscribe();

    _socialChannel = channel;
    _socialRealtimeUserId = currentId;
    _startSocialRefreshTimer();
    unawaited(_refreshSocialData());
  }

  Future<void> _startSocialRealtimeSafely() async {
    try {
      await _startSocialRealtime();
    } catch (error) {
      debugPrint('Social realtime startup failed: $error');
    }
  }

  Future<void> _refreshSocialData() async {
    if (!isAuthenticated || !SupabaseService.isInitialized) return;

    if (_socialRefreshRunning) {
      _socialRefreshPending = true;
      return;
    }

    _socialRefreshRunning = true;

    try {
      do {
        _socialRefreshPending = false;

        await Future.wait([
          _loadFriends(),
          _loadChats(),
          loadNotifications(),
        ]);

        chatEventRevision++;
        notifyListeners();
      } while (_socialRefreshPending);
    } finally {
      _socialRefreshRunning = false;
    }
  }

  Future<void> initialize() async {
    try {
      if (!SupabaseService.isInitialized) {
        authError = SupabaseService.isConfigured
            ? 'Supabase initialization failed. Check the configuration.'
            : 'Supabase is not configured yet. Add the project URL and '
              'publishable key to the app build.';
        return;
      }

      _listenForAuthChanges();

      final user = SupabaseService.currentUser;
      if (user != null) {
        await _loadSupabaseProfile(user.id);
        isAuthenticated = true;
        unawaited(loadPersonalLibraries());
        _fcmRegistrationTask = _registerFcmToken();
        await _startSocialRealtimeSafely();
        await loadFeed();
      }
    } catch (_) {
      isAuthenticated = false;
      needsProfileRecovery = SupabaseService.currentUser != null;
      authError = needsProfileRecovery
          ? 'Your account is signed in, but your profile could not be loaded. Check your connection and retry.'
          : 'Could not restore your account session. Please sign in again.';
    } finally {
      isInitializing = false;
      notifyListeners();
    }
  }

  Future<void> _loadSupabaseProfile(String id) async {
    final profile = await SupabaseService.client
        .from('profiles')
        .select('id, username, display_name, bio, avatar_url, is_profile_complete')
        .eq('id', id)
        .maybeSingle();

    if (profile == null) {
      throw StateError('Your profile has not been created yet.');
    }

    userId = '${profile['id']}';
    username = '${profile['username'] ?? 'Anime Friend'}';
    displayName = '${profile['display_name'] ?? ''}';
    handle = '@$username';
    bio = '${profile['bio'] ?? ''}';
    avatarUrl = profile['avatar_url']?.toString();
    isProfileComplete = profile['is_profile_complete'] == true;
  }

  void _listenForAuthChanges() {
    if (_authStateSubscription != null ||
        !SupabaseService.isInitialized) {
      return;
    }

    _authStateSubscription =
        SupabaseService.client.auth.onAuthStateChange.listen((authState) {
      if (authState.event == AuthChangeEvent.signedIn &&
          _googleSignInPending) {
        _googleSignInPending = false;
        unawaited(Future<void>(() async {
          await _completeGoogleSignIn(authState.session);
        }));
      }
    });
  }

  Future<void> signInWithGoogle() async {
    if (!SupabaseService.isInitialized) {
      authError = 'Google sign-in is not configured yet.';
      notifyListeners();
      return;
    }

    isBusy = true;
    authError = '';
    authMessage = '';
    _googleSignInPending = true;
    notifyListeners();

    try {
      final launched =
          await SupabaseService.instance.signInWithGoogle();

      if (!launched) {
        _googleSignInPending = false;
        authError = 'Could not open Google sign-in. Please try again.';
      }
    } catch (_) {
      _googleSignInPending = false;
      authError = 'Google sign-in could not be started. Please try again.';
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> _completeGoogleSignIn(Session? session) async {
    if (session == null) return;

    isBusy = true;
    notifyListeners();

    try {
      await _loadSupabaseProfile(session.user.id);
      isAuthenticated = true;
      needsProfileRecovery = false;
      authError = '';
      unawaited(loadPersonalLibraries());
      _fcmRegistrationTask = _registerFcmToken();
      await _startSocialRealtimeSafely();
      await loadFeed();
    } catch (_) {
      isAuthenticated = false;
      needsProfileRecovery = true;
      authError =
          'Your Google account is signed in, but your profile could not be loaded. Retry below.';
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> retryProfileRecovery() async {
    final user = SupabaseService.currentUser;

    if (user == null) {
      needsProfileRecovery = false;
      authError = 'Your session has expired. Please sign in again.';
      notifyListeners();
      return;
    }

    isBusy = true;
    authError = '';
    notifyListeners();

    try {
      await _loadSupabaseProfile(user.id);
      isAuthenticated = true;
      unawaited(loadPersonalLibraries());
      _fcmRegistrationTask = _registerFcmToken();
      await _startSocialRealtimeSafely();
      needsProfileRecovery = false;
      authError = '';
      await loadFeed();
    } catch (_) {
      isAuthenticated = false;
      needsProfileRecovery = true;
      authError =
          'Your profile is still unavailable. Check your connection and try again.';
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> signUp(
    String email,
    String password,
    String usernameInput, [
    String displayName = '',
  ]) async {
    _googleSignInPending = false;
    authError = '';
    authMessage = '';

    final normalizedUsername = usernameInput.trim().toLowerCase();

    if (!RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(normalizedUsername)) {
      authError = 'Username must be 3–24 characters using letters, numbers or underscores.';
      notifyListeners();
      return;
    }

    await _performAuth(() async {
      final response = await SupabaseService.instance.signUp(
        email: email,
        password: password,
        username: normalizedUsername,
        displayName: displayName,
      );

      if (response.user == null) {
        throw StateError('Supabase did not return a new user.');
      }

      if (response.session == null) {
        authMessage =
            'Account created. Check your email to verify your address, '
            'then sign in.';
        return;
      }

      await _loadSupabaseProfile(response.user!.id);
      isAuthenticated = true;
      unawaited(loadPersonalLibraries());
      _fcmRegistrationTask = _registerFcmToken();
      await _startSocialRealtimeSafely();
      await loadFeed();
    });
  }

  Future<void> signIn(String email, String password) async {
    _googleSignInPending = false;
    authError = '';
    authMessage = '';

    await _performAuth(() async {
      final response = await SupabaseService.instance.signIn(
        email: email,
        password: password,
      );

      final user = response.user;
      if (user == null) {
        throw StateError('Sign-in did not return a user.');
      }

      await _loadSupabaseProfile(user.id);
      isAuthenticated = true;
      unawaited(loadPersonalLibraries());
      _fcmRegistrationTask = _registerFcmToken();
      await _startSocialRealtimeSafely();
      await loadFeed();
    });
  }

  Future<void> sendPasswordReset(String email) async {
    authError = '';
    authMessage = '';

    if (email.trim().isEmpty) {
      authError = 'Enter your email address first.';
      notifyListeners();
      return;
    }

    await _performAuth(() async {
      await SupabaseService.instance.sendPasswordReset(email);
      authMessage = 'If the account exists, a password reset email has been sent.';
    });
  }

  Future<void> _performAuth(Future<void> Function() action) async {
    isBusy = true;
    notifyListeners();

    try {
      await action();
    } catch (error) {
      final message = error.toString().toLowerCase();
      needsProfileRecovery = SupabaseService.currentUser != null;

      if (needsProfileRecovery) {
        authError =
            'Your account is signed in, but your profile could not be loaded. Retry below.';
      } else if (message.contains('invalid login credentials') ||
          message.contains('invalid_credentials')) {
        authError = 'Incorrect email or password.';
      } else if (message.contains('email not confirmed')) {
        authError = 'Please verify your email before signing in.';
      } else if (message.contains('user already registered') ||
          message.contains('already been registered')) {
        authError = 'An account with these details already exists.';
      } else if (message.contains('password should be at least') ||
          message.contains('weak_password')) {
        authError = 'Choose a stronger password.';
      } else if (message.contains('23505') ||
          message.contains('profiles_username_lower_unique')) {
        authError = 'That username is already taken.';
      } else if (message.contains('socketexception') ||
          message.contains('failed host lookup') ||
          message.contains('network is unreachable') ||
          message.contains('connection refused')) {
        authError = 'Check your internet connection and try again.';
      } else {
        authError = 'Authentication failed. Please check your details and try again.';
      }
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }


  void _listenForFcmTokenRefresh() {
    if (_fcmTokenSubscription != null ||
        !FcmService.instance.isInitialized) {
      return;
    }

    _fcmTokenSubscription =
        FcmService.instance.onTokenRefresh.listen((token) {
      if (isAuthenticated && userId.isNotEmpty) {
        unawaited(_saveFcmToken(token));
      }
    });
  }

  Future<void> _registerFcmToken() async {
    if (!isAuthenticated ||
        userId.isEmpty ||
        !FcmService.instance.isInitialized) {
      return;
    }

    try {
      final permission =
          await FcmService.instance.requestPermission();

      if (permission == null ||
          permission.authorizationStatus ==
              AuthorizationStatus.denied) {
        return;
      }

      _listenForFcmTokenRefresh();

      final token = await FcmService.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _saveFcmToken(token);
      }
    } catch (error) {
      debugPrint('FCM token registration failed: $error');
    }
  }

  Future<void> _saveFcmToken(String token) async {
    if (!isAuthenticated ||
        userId.isEmpty ||
        !SupabaseService.isInitialized ||
        token.isEmpty) {
      return;
    }

    try {
      await SupabaseService.client
          .from('user_fcm_tokens')
          .upsert({
        'user_id': userId,
        'token': token,
        'platform': 'android',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'token');

      _registeredFcmToken = token;
    } catch (error) {
      debugPrint('Could not save FCM token: $error');
    }
  }

  Future<void> _removeFcmToken() async {
    if (!SupabaseService.isInitialized || userId.isEmpty) {
      return;
    }

    try {
      final token = _registeredFcmToken.isNotEmpty
          ? _registeredFcmToken
          : await FcmService.instance.getToken();

      if (token == null || token.isEmpty) return;

      await SupabaseService.client
          .from('user_fcm_tokens')
          .delete()
          .eq('user_id', userId)
          .eq('token', token);

      _registeredFcmToken = '';
    } catch (error) {
      debugPrint('Could not remove this device FCM token: $error');
    }
  }

  void _applyUser(Map<String, dynamic> user) {
    userId = '${user['id'] ?? ''}';
    username = '${user['username'] ?? 'Anime Friend'}';
    displayName = '${user['display_name'] ?? ''}';
    handle = '@$username';
    bio = '${user['bio'] ?? ''}';
    avatarUrl = (user['avatar_url'] ?? user['avatar'])?.toString();
    isProfileComplete = user['is_profile_complete'] == true;
  }

  Future<void> loadPersonalLibraries() async {
    if (!isAuthenticated ||
        !SupabaseService.isInitialized ||
        userId.isEmpty) {
      return;
    }

    final requestedUserId = userId;

    await Future.wait([
      _loadLibrary(requestedUserId),
      _loadMangaLibrary(requestedUserId),
    ]);

    if (_isCurrentLibraryUser(requestedUserId)) {
      notifyListeners();
    }
  }

  bool _isCurrentLibraryUser(String expectedUserId) {
    return isAuthenticated &&
        userId == expectedUserId &&
        SupabaseService.currentUser?.id == expectedUserId;
  }

  Future<void> loadData() async {
    if (!isAuthenticated) {
      return;
    }

    await Future.wait([
      loadPersonalLibraries(),
      _loadRooms(),
      _loadChats(),
      _loadFriends(),
    ]);
    notifyListeners();
  }

  Future<void> loadFeed() async {
    if (!isAuthenticated || !SupabaseService.isInitialized) {
      return;
    }

    try {
      final response = await SupabaseService.client.rpc(
        'get_feed_posts',
        params: {'p_limit': 30},
      );

      final rows = (response as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(Post.fromSupabase)
          .toList();

      _posts
        ..clear()
        ..addAll(rows);
      feedError = '';
    } catch (_) {
      feedError = 'Could not load the Feed. Please try again.';
    }

    notifyListeners();
  }

  Future<void> _loadLibrary(String expectedUserId) async {
    if (!SupabaseService.isInitialized ||
        !_isCurrentLibraryUser(expectedUserId)) {
      return;
    }

    try {
      const pageSize = 200;
      var offset = 0;
      final rows = <Map<String, dynamic>>[];

      while (true) {
        final response = await SupabaseService.client
            .from('anime_library')
            .select(
              'id, anime_id, anime_title, cover_url, status, '
              'episodes_watched, total_episodes, personal_rating, '
              'started_at, completed_at, rewatch_count, priority, notes',
            )
            .eq('user_id', expectedUserId)
            .order('id')
            .range(offset, offset + pageSize - 1);

        if (!_isCurrentLibraryUser(expectedUserId)) return;

        final page = (response as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList();

        rows.addAll(page);
        if (page.length < pageSize) break;
        offset += pageSize;
      }

      if (!_isCurrentLibraryUser(expectedUserId)) return;
      _watchlist.clear();
      _libraryIdsByTitle.clear();
      _animeLibraryEntriesById.clear();

      for (final row in rows) {
        final title = '${row['anime_title'] ?? ''}';
        final animeId = '${row['anime_id'] ?? ''}';
        if (title.isEmpty || animeId.isEmpty) continue;

        _watchlist.add(title);
        _libraryIdsByTitle[title] = animeId;
        _animeLibraryEntriesById[animeId] =
            Map<String, dynamic>.from(row);
      }

      animeError = '';
    } catch (_) {
      if (_isCurrentLibraryUser(expectedUserId)) {
        animeError = 'Could not load your anime library. Please try again.';
      }
    }
  }

  Future<void> _loadMangaLibrary(String expectedUserId) async {
    if (!SupabaseService.isInitialized ||
        !_isCurrentLibraryUser(expectedUserId)) {
      return;
    }

    try {
      const pageSize = 200;
      var offset = 0;
      final rows = <Map<String, dynamic>>[];

      while (true) {
        final response = await SupabaseService.client
            .from('manga_library')
            .select(
              'id, manga_id, manga_title, cover_url, status, '
              'chapters_read, total_chapters, volumes_read, total_volumes, '
              'personal_rating, started_at, completed_at, '
              'reread_count, priority, notes',
            )
            .eq('user_id', expectedUserId)
            .order('id')
            .range(offset, offset + pageSize - 1);

        if (!_isCurrentLibraryUser(expectedUserId)) return;

        final page = (response as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList();

        rows.addAll(page);
        if (page.length < pageSize) break;
        offset += pageSize;
      }

      if (!_isCurrentLibraryUser(expectedUserId)) return;
      _mangaLibraryEntriesById.clear();

      for (final row in rows) {
        final mangaId = '${row['manga_id'] ?? ''}';
        if (mangaId.isEmpty) continue;

        _mangaLibraryEntriesById[mangaId] =
            Map<String, dynamic>.from(row);
      }

      mangaError = '';
    } catch (_) {
      if (_isCurrentLibraryUser(expectedUserId)) {
        mangaError = 'Could not load your manga library. Please try again.';
      }
    }
  }

  Future<bool> addMangaToLibrary(MangaItem item) async {
    mangaError = '';

    if (!SupabaseService.isInitialized || userId.isEmpty) {
      mangaError = 'Please sign in before adding manga to your library.';
      notifyListeners();
      return false;
    }

    final mangaId = int.tryParse(item.id);
    if (mangaId == null || mangaId <= 0 || item.name.trim().isEmpty) {
      mangaError = 'This manga has invalid information and cannot be added.';
      notifyListeners();
      return false;
    }

    if (_mangaLibraryEntriesById.containsKey('$mangaId')) {
      mangaError = 'This manga is already in your library.';
      notifyListeners();
      return false;
    }

    final expectedUserId = userId;

    try {
      final response = await SupabaseService.client
          .from('manga_library')
          .insert({
            'manga_id': mangaId,
            'manga_title': item.name,
            'cover_url': item.coverUrl,
            'status': 'plan_to_read',
          })
          .select(
            'id, manga_id, manga_title, cover_url, status, '
            'chapters_read, total_chapters, volumes_read, total_volumes, '
            'personal_rating, started_at, completed_at, reread_count, priority, notes',
          )
          .single();

      if (!_isCurrentLibraryUser(expectedUserId)) return false;

      _mangaLibraryEntriesById['$mangaId'] =
          Map<String, dynamic>.from(response);

      mangaError = '';
      notifyListeners();
      return true;
    } catch (error, stackTrace) {
      if (!_isCurrentLibraryUser(expectedUserId)) return false;
      debugPrint('Manga library insert failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      mangaError = 'Could not add this manga. Please try again.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateMangaLibraryEntry({
    required String mangaId,
    String? status,
    int? chaptersRead,
    int? totalChapters,
    int? volumesRead,
    int? totalVolumes,
    int? personalRating,
    int? rereadCount,
    int? priority,
    String? notes,
    DateTime? startedAt,
    DateTime? completedAt,
    bool clearStartedAt = false,
    bool clearCompletedAt = false,
    bool clearTotalChapters = false,
    bool clearTotalVolumes = false,
    bool clearPersonalRating = false,
  }) async {
    mangaError = '';

    if (!SupabaseService.isInitialized || userId.isEmpty) {
      mangaError = 'Please sign in before updating your manga library.';
      notifyListeners();
      return false;
    }

    final parsedId = int.tryParse(mangaId);
    if (parsedId == null || parsedId <= 0) {
      mangaError = 'Invalid manga ID.';
      notifyListeners();
      return false;
    }

    const allowedStatuses = {
      'reading',
      'completed',
      'on_hold',
      'dropped',
      'plan_to_read',
    };

    if (status != null && !allowedStatuses.contains(status)) {
      mangaError = 'Invalid manga reading status.';
      notifyListeners();
      return false;
    }

    if (chaptersRead != null && chaptersRead < 0 ||
        volumesRead != null && volumesRead < 0 ||
        totalChapters != null && totalChapters <= 0 ||
        totalVolumes != null && totalVolumes <= 0 ||
        personalRating != null &&
            (personalRating < 1 || personalRating > 10)) {
      mangaError = 'Check your chapter, volume, and rating values.';
      notifyListeners();
      return false;
    }

    if ((rereadCount != null && rereadCount < 0) ||
        (priority != null && (priority < 1 || priority > 3)) ||
        (notes != null && notes.length > 500)) {
      mangaError = 'Check reread count, priority, and notes (maximum 500 characters).';
      notifyListeners();
      return false;
    }

    if ((clearTotalChapters && totalChapters != null) ||
        (clearTotalVolumes && totalVolumes != null) ||
        (clearPersonalRating && personalRating != null)) {
      mangaError = 'Choose a value or clear it, not both.';
      notifyListeners();
      return false;
    }

    final current = _mangaLibraryEntriesById[mangaId];

    if (current == null) {
      mangaError = 'This manga is not in your library.';
      notifyListeners();
      return false;
    }

    if ((startedAt != null && clearStartedAt) ||
        (completedAt != null && clearCompletedAt)) {
      mangaError = 'Choose a date or clear it, not both.';
      notifyListeners();
      return false;
    }

    final effectiveStartDate = clearStartedAt
        ? null
        : startedAt ??
            DateTime.tryParse(current['started_at']?.toString() ?? '');
    final effectiveCompletionDate = clearCompletedAt
        ? null
        : completedAt ??
            DateTime.tryParse(current['completed_at']?.toString() ?? '');

    if (effectiveStartDate != null &&
        effectiveCompletionDate != null &&
        effectiveStartDate.isAfter(effectiveCompletionDate)) {
      mangaError = 'Start date cannot be after completion date.';
      notifyListeners();
      return false;
    }

    final currentChapters = current['chapters_read'] is num
        ? (current['chapters_read'] as num).toInt()
        : 0;
    final currentVolumes = current['volumes_read'] is num
        ? (current['volumes_read'] as num).toInt()
        : 0;
    final effectiveChapters = chaptersRead ?? currentChapters;
    final effectiveVolumes = volumesRead ?? currentVolumes;

    final currentTotalChapters = current['total_chapters'] is num
        ? (current['total_chapters'] as num).toInt()
        : null;
    final currentTotalVolumes = current['total_volumes'] is num
        ? (current['total_volumes'] as num).toInt()
        : null;
    final effectiveTotalChapters = clearTotalChapters
        ? null
        : totalChapters ?? currentTotalChapters;
    final effectiveTotalVolumes = clearTotalVolumes
        ? null
        : totalVolumes ?? currentTotalVolumes;

    if (effectiveTotalChapters != null &&
            effectiveChapters > effectiveTotalChapters ||
        effectiveTotalVolumes != null &&
            effectiveVolumes > effectiveTotalVolumes) {
      mangaError = 'Reading progress cannot exceed the known total.';
      notifyListeners();
      return false;
    }

    final updates = <String, dynamic>{};

    if (status != null) updates['status'] = status;
    if (chaptersRead != null) updates['chapters_read'] = chaptersRead;
    if (totalChapters != null || clearTotalChapters) {
      updates['total_chapters'] =
          clearTotalChapters ? null : totalChapters;
    }
    if (volumesRead != null) updates['volumes_read'] = volumesRead;
    if (totalVolumes != null || clearTotalVolumes) {
      updates['total_volumes'] =
          clearTotalVolumes ? null : totalVolumes;
    }
    if (personalRating != null || clearPersonalRating) {
      updates['personal_rating'] =
          clearPersonalRating ? null : personalRating;
    }
    if (rereadCount != null) updates['reread_count'] = rereadCount;
    if (priority != null) updates['priority'] = priority;
    if (notes != null) {
      updates['notes'] = notes.trim().isEmpty ? null : notes.trim();
    }

    final today = DateTime.now().toIso8601String().split('T').first;
    var effectiveStatus = resolveMangaLibraryStatus(
      currentStatus: current['status']?.toString(),
      requestedStatus: status,
      chaptersRead: effectiveChapters,
      totalChapters: effectiveTotalChapters,
      volumesRead: effectiveVolumes,
      totalVolumes: effectiveTotalVolumes,
      chaptersChanged: chaptersRead != null,
      chapterTotalChanged: totalChapters != null || clearTotalChapters,
      volumesChanged: volumesRead != null,
      volumeTotalChanged: totalVolumes != null || clearTotalVolumes,
    );

    if (effectiveStatus != current['status']) {
      updates['status'] = effectiveStatus;
    }

    final shouldUpdateAutomaticDates =
        status != null ||
        chaptersRead != null ||
        volumesRead != null ||
        effectiveStatus != current['status'];

    if (shouldUpdateAutomaticDates) {
      if ((effectiveStatus == 'reading' ||
              effectiveStatus == 'completed') &&
          current['started_at'] == null &&
          current['completed_at'] == null) {
        updates['started_at'] = today;
      }

      if (effectiveStatus == 'completed') {
        if (current['completed_at'] == null) {
          updates['completed_at'] = today;
        }
      } else if (status != null ||
          effectiveStatus != current['status']) {
        updates['completed_at'] = null;
      }
    }

    if (startedAt != null || clearStartedAt) {
      updates['started_at'] =
          clearStartedAt ? null : startedAt!.toIso8601String().split('T').first;
    }
    if (completedAt != null || clearCompletedAt) {
      updates['completed_at'] = clearCompletedAt
          ? null
          : completedAt!.toIso8601String().split('T').first;
    }

    final savedStartDate = DateTime.tryParse(
      (updates.containsKey('started_at')
              ? updates['started_at']
              : current['started_at'])
          ?.toString() ?? '',
    );
    final savedCompletionDate = DateTime.tryParse(
      (updates.containsKey('completed_at')
              ? updates['completed_at']
              : current['completed_at'])
          ?.toString() ?? '',
    );

    if (savedStartDate != null &&
        savedCompletionDate != null &&
        savedStartDate.isAfter(savedCompletionDate)) {
      mangaError = 'Start date cannot be after completion date.';
      notifyListeners();
      return false;
    }

    if (updates.isEmpty) return true;

    final expectedUserId = userId;

    try {
      final response = await SupabaseService.client
          .from('manga_library')
          .update(updates)
          .eq('manga_id', parsedId)
          .eq('user_id', expectedUserId)
          .select('id')
          .maybeSingle();

      if (!_isCurrentLibraryUser(expectedUserId)) return false;

      if (response == null) {
        mangaError = 'Manga library entry was not found. Please reload.';
        notifyListeners();
        return false;
      }

      _mangaLibraryEntriesById[mangaId] = {
        ...current,
        ...updates,
      };

      mangaError = '';
      notifyListeners();
      return true;
    } catch (_) {
      if (!_isCurrentLibraryUser(expectedUserId)) return false;
      mangaError = 'Could not update your manga progress. Please try again.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> removeMangaFromLibrary(String mangaId) async {
    mangaError = '';

    if (!SupabaseService.isInitialized || userId.isEmpty) {
      mangaError = 'Please sign in before editing your manga library.';
      notifyListeners();
      return false;
    }

    final parsedId = int.tryParse(mangaId);
    if (parsedId == null || parsedId <= 0) {
      mangaError = 'Invalid manga ID.';
      notifyListeners();
      return false;
    }

    final expectedUserId = userId;

    try {
      final response = await SupabaseService.client
          .from('manga_library')
          .delete()
          .eq('manga_id', parsedId)
          .eq('user_id', expectedUserId)
          .select('id');

      if (!_isCurrentLibraryUser(expectedUserId)) return false;

      if (response.isEmpty) {
        mangaError = 'Manga was not found in your library. Please reload.';
        notifyListeners();
        return false;
      }

      _mangaLibraryEntriesById.remove(mangaId);
      mangaError = '';
      notifyListeners();
      return true;
    } catch (_) {
      if (!_isCurrentLibraryUser(expectedUserId)) return false;
      mangaError = 'Could not remove this manga. Please try again.';
      notifyListeners();
      return false;
    }
  }

  Future<void> _loadRooms() async {
    try {
      final response = await api.get('/api/watch/rooms');
      _rooms
        ..clear()
        ..addAll((response['rooms'] as List<dynamic>? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(WatchRoom.fromJson));
      roomError = '';
    } on ApiException catch (error) {
      roomError = error.message;
    }
  }

  Future<void> _loadChats() async {
    if (!SupabaseService.isInitialized) return;

    try {
      final client = SupabaseService.client;
      final currentId = SupabaseService.currentUser?.id ?? userId;
      if (currentId.isEmpty) return;

      final rows = await client
          .from('conversations')
          .select(
            'id,user_one_id,user_two_id,'
            'user_one:profiles!conversations_user_one_id_fkey(id,username,avatar_url),'
            'user_two:profiles!conversations_user_two_id_fkey(id,username,avatar_url)',
          )
          .or('user_one_id.eq.$currentId,user_two_id.eq.$currentId')
          .order('created_at', ascending: false);

      final loaded = <Conversation>[];

      for (final raw in rows) {
        final row = Map<String, dynamic>.from(raw);
        final otherUser = row['user_one_id'] == currentId
            ? Map<String, dynamic>.from(row['user_two'] as Map)
            : Map<String, dynamic>.from(row['user_one'] as Map);

        final conversationId = '${row['id']}';

        final lastMessage = await client
            .from('messages')
            .select('body,created_at')
            .eq('conversation_id', conversationId)
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();

        final unreadMessages = await client
            .from('messages')
            .select('id')
            .eq('conversation_id', conversationId)
            .neq('sender_id', currentId)
            .isFilter('read_at', null);

        final createdAt = DateTime.tryParse(
          '${lastMessage?['created_at'] ?? ''}',
        )?.toLocal();

        loaded.add(
          Conversation(
            userId: '${otherUser['id'] ?? ''}',
            name: '${otherUser['username'] ?? 'Friend'}',
      avatarUrl: otherUser['avatar_url']?.toString(),
            message: '${lastMessage?['body'] ?? 'Start a conversation'}',
            time: createdAt == null
                ? ''
                : '${createdAt.hour.toString().padLeft(2, '0')}:'
                  '${createdAt.minute.toString().padLeft(2, '0')}',
            unreadCount: unreadMessages.length,
          ),
        );
      }

      _conversations
        ..clear()
        ..addAll(loaded);
    } catch (_) {
      authError = 'Could not load conversations. Please refresh and try again.';
    }
  }

  Future<void> _loadFriends() async {
    try {
      final client = SupabaseService.client;
      final currentId = SupabaseService.currentUser?.id ?? userId;

      if (currentId.isEmpty) {
        throw StateError('You must be signed in to load friends.');
      }

      final acceptedRows = await client
          .from('friend_requests')
          .select(
            'id,sender_id,receiver_id,'
            'sender:profiles!friend_requests_sender_id_fkey(id,username),'
            'receiver:profiles!friend_requests_receiver_id_fkey(id,username)',
          )
          .eq('status', 'accepted')
          .or('sender_id.eq.$currentId,receiver_id.eq.$currentId');

      final incomingRows = await client
          .from('friend_requests')
          .select(
            'id,sender:profiles!friend_requests_sender_id_fkey(username)',
          )
          .eq('receiver_id', currentId)
          .eq('status', 'pending')
          .order('created_at', ascending: false);

      _friends
        ..clear()
        ..addAll(acceptedRows.whereType<Map<String, dynamic>>().map((row) {
          final sender = row['sender'] is Map
              ? Map<String, dynamic>.from(row['sender'] as Map)
              : <String, dynamic>{};

          final receiver = row['receiver'] is Map
              ? Map<String, dynamic>.from(row['receiver'] as Map)
              : <String, dynamic>{};

          final otherUser = row['sender_id'] == currentId
              ? receiver
              : sender;

          return {
            'id': '${otherUser['id'] ?? ''}',
            'username': '${otherUser['username'] ?? 'Anime Friend'}',
          };
        }));

      _friendRequests
        ..clear()
        ..addAll(incomingRows.whereType<Map<String, dynamic>>().map((row) {
          final sender = row['sender'] is Map
              ? Map<String, dynamic>.from(row['sender'] as Map)
              : <String, dynamic>{};

          return {
            'id': '${row['id'] ?? ''}',
            'user': sender,
          };
        }));

      friendError = '';
    } catch (error) {
      friendError = 'Could not load friends. Please refresh and try again.';
    }
  }

  Future<bool> sendFriendRequest(String usernameInput) async {
    final targetUsername = usernameInput.trim().toLowerCase();

    if (targetUsername.isEmpty) {
      friendError = 'Enter a username.';
      notifyListeners();
      return false;
    }

    try {
      final client = SupabaseService.client;
      final currentId = SupabaseService.currentUser?.id ?? userId;

      if (currentId.isEmpty) {
        throw StateError('You must be signed in.');
      }

      final target = await client
          .from('profiles')
          .select('id,username')
          .eq('username', targetUsername)
          .maybeSingle();

      if (target == null) {
        friendError = 'No account found with that username.';
        notifyListeners();
        return false;
      }

      final targetId = '${target['id']}';

      if (targetId == currentId) {
        friendError = 'You cannot send a friend request to yourself.';
        notifyListeners();
        return false;
      }

      await client.from('friend_requests').insert({
        'sender_id': currentId,
        'receiver_id': targetId,
      });

      friendError = 'Friend request sent.';
      await _loadFriends();

      if (friendError.isEmpty) {
        friendError = 'Friend request sent.';
      }

      notifyListeners();
      return true;
    } catch (error) {
      final message = error.toString().toLowerCase();

      if (message.contains('friend_requests_unique_active_pair') ||
          message.contains('duplicate key')) {
        friendError = 'A pending request or friendship already exists.';
      } else {
        friendError = 'Could not send friend request. Please try again.';
      }

      notifyListeners();
      return false;
    }
  }

  Future<void> respondToFriendRequest(
    String requestId, {
    required bool accept,
  }) async {
    try {
      final client = SupabaseService.client;
      final currentId = SupabaseService.currentUser?.id ?? userId;

      final updated = await client
          .from('friend_requests')
          .update({'status': accept ? 'accepted' : 'rejected'})
          .eq('id', requestId)
          .eq('receiver_id', currentId)
          .eq('status', 'pending')
          .select('id');

      if (updated.isEmpty) {
        friendError = 'This friend request is no longer available.';
      } else {
        await client
            .from('notifications')
            .update({
              'read_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('user_id', currentId)
            .eq('related_id', requestId)
            .eq('type', 'friend_request');

        await _loadFriends();
        await loadNotifications();

        if (friendError.isEmpty) {
          friendError = accept ? 'Friend request accepted.' : '';
        }
      }
    } catch (error) {
      friendError = 'Could not update this friend request. Please try again.';
    }

    notifyListeners();
  }

  Future<void> removeFriend(String friendId) async {
    try {
      final client = SupabaseService.client;
      final currentId = SupabaseService.currentUser?.id ?? userId;

      if (currentId.isEmpty || friendId.isEmpty || friendId == currentId) {
        friendError = 'Invalid friend selection.';
        notifyListeners();
        return;
      }

      await client
          .from('friend_requests')
          .delete()
          .eq('status', 'accepted')
          .or(
            'and(sender_id.eq.$currentId,receiver_id.eq.$friendId),'
            'and(sender_id.eq.$friendId,receiver_id.eq.$currentId)',
          );

      await _loadFriends();
      if (friendError.isEmpty) {
        friendError = '';
      }
    } catch (error) {
      friendError = 'Could not remove this friend. Please try again.';
    }

    notifyListeners();
  }

  Future<void> searchAnime(String query) async {
    final value = query.trim();
    final generation = ++_animeSearchGeneration;
    if (value.isEmpty) {
      _anime.clear();
      animeError = '';
      notifyListeners();
      return;
    }
    try {
      final response = await api.get('/api/anime/search', query: {'q': value});
      if (generation != _animeSearchGeneration) {
        return;
      }
      _anime
        ..clear()
        ..addAll((response['results'] as List<dynamic>? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(AnimeItem.fromJson));
      animeError = '';
    } on ApiException catch (error) {
      if (generation == _animeSearchGeneration) {
        animeError = error.message;
      }
    }
    if (generation == _animeSearchGeneration) {
      notifyListeners();
    }
  }

  Future<void> loadNotifications() async {
    if (!SupabaseService.isInitialized || userId.isEmpty) return;

    final requestId = ++_notificationRequestGeneration;
    notificationsLoading = true;
    notificationError = '';
    notifyListeners();

    try {
      final response = await SupabaseService.client
          .from('notifications')
          .select(
            'id,type,related_id,read_at,created_at,'
            'actor:profiles!notifications_actor_id_fkey(username)',
          )
          .eq('user_id', userId)
          .inFilter('type', ['friend_request', 'friend_accepted'])
          .order('created_at', ascending: false)
          .limit(100);

      if (requestId != _notificationRequestGeneration) return;

      _notifications
        ..clear()
        ..addAll(response.whereType<Map<String, dynamic>>().map((raw) {
          final row = Map<String, dynamic>.from(raw);
          final actor = row['actor'] is Map
              ? Map<String, dynamic>.from(row['actor'] as Map)
              : <String, dynamic>{};

          return {
            'id': row['id'],
            'type': row['type'],
            'relatedId': row['related_id']?.toString() ?? '',
            'actorUsername': actor['username'] ?? 'Anime Friend',
            'readAt': row['read_at'],
            'createdAt': row['created_at'],
          };
        }));
    } catch (error) {
      if (requestId == _notificationRequestGeneration) {
        notificationError =
            'Could not load friend activity. Check your connection and retry.';
        debugPrint('Could not load notifications: $error');
      }
    } finally {
      if (requestId == _notificationRequestGeneration) {
        notificationsLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> markNotificationsRead() async {
    if (!SupabaseService.isInitialized || userId.isEmpty) return;

    final readAt = DateTime.now().toUtc().toIso8601String();

    try {
      await SupabaseService.client
          .from('notifications')
          .update({'read_at': readAt})
          .eq('user_id', userId)
          .isFilter('read_at', null)
          .inFilter('type', ['friend_request', 'friend_accepted']);

      for (final item in _notifications) {
        if (item['type'] == 'friend_request' ||
            item['type'] == 'friend_accepted') {
          item['readAt'] ??= readAt;
        }
      }
    } catch (error) {
      debugPrint('Could not mark notifications read: $error');
    }

    notifyListeners();
  }

  Future<void> loadNews({String query = '', String category = ''}) async {
    final requestId = ++_newsRequestGeneration;
    newsLoading = true;
    newsError = '';
    notifyListeners();

    try {
      final articles = await _newsService.getNews(
        query: query,
        category: category,
      );

      if (requestId != _newsRequestGeneration) return;

      _newsItems
        ..clear()
        ..addAll(articles);
    } catch (error) {
      if (requestId == _newsRequestGeneration) {
        newsError =
            'Could not load anime news. Check your internet connection and retry.';
        debugPrint('Could not load anime news: $error');
      }
    } finally {
      if (requestId == _newsRequestGeneration) {
        newsLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadNotificationNews() async {
    final requestId = ++_notificationNewsRequestGeneration;
    notificationNewsLoading = true;
    notificationNewsError = '';
    notifyListeners();

    try {
      final articles = await _newsService.getNews();

      if (requestId != _notificationNewsRequestGeneration) return;

      _notificationNewsItems
        ..clear()
        ..addAll(articles);
    } catch (error) {
      if (requestId == _notificationNewsRequestGeneration) {
        notificationNewsError =
            'Could not load anime news. Check your internet connection and retry.';
        debugPrint('Could not load notification news: $error');
      }
    } finally {
      if (requestId == _notificationNewsRequestGeneration) {
        notificationNewsLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> createPost(String text) async {
    final value = text.trim();
    if (value.isEmpty || value.length > 4000) {
      return;
    }

    if (!isAuthenticated ||
        userId.isEmpty ||
        !SupabaseService.isInitialized) {
      feedError = 'Please sign in to create a post.';
      notifyListeners();
      return;
    }

    try {
      await SupabaseService.client.from('posts').insert({
        'user_id': userId,
        'content': value,
      });
      await loadFeed();
    } catch (_) {
      feedError = 'Could not publish your post. Please try again.';
      notifyListeners();
    }
  }

  Future<bool> editPost(String postId, String text) async {
    final value = text.trim();

    if (value.isEmpty || value.length > 4000) {
      feedError = 'Post must contain between 1 and 4000 characters.';
      notifyListeners();
      return false;
    }

    if (!isAuthenticated ||
        userId.isEmpty ||
        !SupabaseService.isInitialized) {
      feedError = 'Please sign in to edit your post.';
      notifyListeners();
      return false;
    }

    try {
      final updated = await SupabaseService.client
          .from('posts')
          .update({'content': value})
          .eq('id', postId)
          .eq('user_id', userId)
          .select('id');

      if (updated.isEmpty) {
        feedError = 'Post not found or you cannot edit it.';
        notifyListeners();
        return false;
      }

      await loadFeed();
      return true;
    } catch (_) {
      feedError = 'Could not edit your post. Please try again.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> deletePost(String postId) async {
    if (!isAuthenticated ||
        userId.isEmpty ||
        !SupabaseService.isInitialized) {
      feedError = 'Please sign in to delete your post.';
      notifyListeners();
      return false;
    }

    try {
      final deleted = await SupabaseService.client
          .from('posts')
          .delete()
          .eq('id', postId)
          .eq('user_id', userId)
          .select('id');

      if (deleted.isEmpty) {
        feedError = 'Post not found or you cannot delete it.';
        notifyListeners();
        return false;
      }

      await loadFeed();
      return true;
    } catch (_) {
      feedError = 'Could not delete your post. Please try again.';
      notifyListeners();
      return false;
    }
  }

  Future<void> toggleLike(String postId) async {
    final index = _posts.indexWhere((post) => post.id == postId);
    if (index < 0 ||
        !isAuthenticated ||
        userId.isEmpty ||
        !SupabaseService.isInitialized) {
      return;
    }

    final wasLiked = _posts[index].liked;

    try {
      final likes = SupabaseService.client.from('post_likes');

      if (wasLiked) {
        await likes
            .delete()
            .eq('post_id', postId)
            .eq('user_id', userId);
      } else {
        await likes.insert({
          'post_id': postId,
          'user_id': userId,
          'value': 1,
        });
      }

      await loadFeed();
    } catch (_) {
      feedError = 'Could not update your like. Please try again.';
      notifyListeners();
    }
  }


  Future<void> loadComments(String postId) async {
    if (!isAuthenticated || !SupabaseService.isInitialized) {
      commentError = 'Please sign in to view comments.';
      notifyListeners();
      return;
    }

    try {
      final response = await SupabaseService.client
          .from('post_comments')
          .select('*, profiles!post_comments_user_id_fkey(username, display_name)')
          .eq('post_id', postId)
          .order('created_at');

      _commentsByPost[postId] = (response as List)
          .whereType<Map<String, dynamic>>()
          .map(PostComment.fromSupabase)
          .toList();

      commentError = '';
    } catch (_) {
      commentError = 'Could not load comments. Please try again.';
    }
    notifyListeners();
  }

  Future<bool> addComment(
    String postId,
    String content, {
    String? parentCommentId,
  }) async {
    final value = content.trim();

    if (value.isEmpty || value.length > 1500) {
      commentError = 'Comments must be between 1 and 1500 characters.';
      notifyListeners();
      return false;
    }

    if (!isAuthenticated || userId.isEmpty ||
        !SupabaseService.isInitialized) {
      commentError = 'Please sign in to comment.';
      notifyListeners();
      return false;
    }

    commentError = '';

    try {
      await SupabaseService.client.from('post_comments').insert({
        'post_id': postId,
        'user_id': userId,
        'content': value,
        'parent_comment_id': parentCommentId,
      });

      // Saving succeeded, even if a later refresh fails.
      await loadComments(postId);
      await loadFeed();
      return true;
    } catch (_) {
      commentError = 'Could not add your comment. Please try again.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> editComment(
    String commentId,
    String postId,
    String content,
  ) async {
    final value = content.trim();

    if (value.isEmpty || value.length > 1500) {
      commentError = 'Comments must be between 1 and 1500 characters.';
      notifyListeners();
      return false;
    }

    if (!isAuthenticated || !SupabaseService.isInitialized) {
      commentError = 'Please sign in to edit comments.';
      notifyListeners();
      return false;
    }

    try {
      final response = await SupabaseService.client
          .from('post_comments')
          .update({'content': value})
          .eq('id', commentId)
          .eq('user_id', userId)
          .select('id');

      if (response.isEmpty) {
        commentError = 'Comment could not be edited. It may no longer exist.';
        notifyListeners();
        return false;
      }

      commentError = '';
      await loadComments(postId);
      return true;
    } catch (_) {
      commentError = 'Could not edit your comment. Please try again.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteComment(String commentId, String postId) async {
    if (!isAuthenticated || !SupabaseService.isInitialized) {
      commentError = 'Please sign in to delete comments.';
      notifyListeners();
      return false;
    }

    try {
      final response = await SupabaseService.client
          .from('post_comments')
          .delete()
          .eq('id', commentId)
          .eq('user_id', userId)
          .select('id');

      if (response.isEmpty) {
        commentError = 'Comment could not be deleted. It may no longer exist.';
        notifyListeners();
        return false;
      }

      commentError = '';
      await loadComments(postId);
      await loadFeed();
      return true;
    } catch (_) {
      commentError = 'Could not delete your comment. Please try again.';
      notifyListeners();
      return false;
    }
  }

  Future<void> toggleWatchlist(AnimeItem item) async {
    if (_watchlist.contains(item.name)) {
      await removeFromWatchlist(item.name);
      return;
    }

    final animeId = int.tryParse(item.id);
    if (!SupabaseService.isInitialized ||
        animeId == null ||
        animeId <= 0 ||
        userId.isEmpty) {
      animeError = 'Could not save this anime. Please try again.';
      notifyListeners();
      return;
    }

    final expectedUserId = userId;

    try {
      final response = await SupabaseService.client
          .from('anime_library')
          .insert({
            'anime_id': animeId,
            'anime_title': item.name,
            'cover_url': item.coverUrl,
            'status': 'plan_to_watch',
          })
          .select(
            'id, anime_id, anime_title, cover_url, status, '
            'episodes_watched, total_episodes, personal_rating, '
            'started_at, completed_at, rewatch_count, priority, notes',
          )
          .single();

      if (!_isCurrentLibraryUser(expectedUserId)) return;

      _watchlist.add(item.name);
      _libraryIdsByTitle[item.name] = item.id;
      _animeLibraryEntriesById[item.id] =
          Map<String, dynamic>.from(response);

      animeError = '';
    } catch (_) {
      if (!_isCurrentLibraryUser(expectedUserId)) return;
      animeError = 'Could not add this anime to your library. Please try again.';
    }

    if (_isCurrentLibraryUser(expectedUserId)) {
      notifyListeners();
    }
  }

  Future<void> removeFromWatchlist(String title) async {
    final mediaId = _libraryIdsByTitle[title];
    final animeId = int.tryParse(mediaId ?? '');

    if (!SupabaseService.isInitialized ||
        animeId == null ||
        userId.isEmpty) {
      animeError = 'Could not remove this anime. Please try again.';
      notifyListeners();
      return;
    }

    final expectedUserId = userId;

    try {
      final response = await SupabaseService.client
          .from('anime_library')
          .delete()
          .eq('anime_id', animeId)
          .eq('user_id', expectedUserId)
          .select('id');

      if (!_isCurrentLibraryUser(expectedUserId)) return;

      if (response.isEmpty) {
        animeError = 'Anime was not found in your library. Please reload.';
      } else {
        _watchlist.remove(title);
        _libraryIdsByTitle.remove(title);
        _animeLibraryEntriesById.remove(mediaId);
        animeError = '';
      }
    } catch (_) {
      if (!_isCurrentLibraryUser(expectedUserId)) return;
      animeError = 'Could not remove this anime. Please try again.';
    }

    if (_isCurrentLibraryUser(expectedUserId)) {
      notifyListeners();
    }
  }

  Future<void> updateAnimeLibraryEntry({
    required String animeId,
    String? status,
    int? episodesWatched,
    int? totalEpisodes,
    int? personalRating,
    int? rewatchCount,
    int? priority,
    String? notes,
    DateTime? startedAt,
    DateTime? completedAt,
    bool clearStartedAt = false,
    bool clearCompletedAt = false,
    bool clearTotalEpisodes = false,
    bool clearPersonalRating = false,
  }) async {
    animeError = '';

    const allowedStatuses = {
      'watching',
      'completed',
      'on_hold',
      'dropped',
      'plan_to_watch',
    };

    final numericId = int.tryParse(animeId);
    if (!SupabaseService.isInitialized ||
        numericId == null ||
        userId.isEmpty) {
      animeError = 'Please sign in before updating your anime library.';
      notifyListeners();
      return;
    }

    if (status != null && !allowedStatuses.contains(status)) {
      animeError = 'Invalid anime status.';
      notifyListeners();
      return;
    }

    if (episodesWatched != null && episodesWatched < 0) {
      animeError = 'Episode progress cannot be negative.';
      notifyListeners();
      return;
    }

    if (totalEpisodes != null && totalEpisodes <= 0) {
      animeError = 'Total episodes must be greater than zero.';
      notifyListeners();
      return;
    }

    if (personalRating != null &&
        (personalRating < 1 || personalRating > 10)) {
      animeError = 'Rating must be between 1 and 10.';
      notifyListeners();
      return;
    }

    if ((rewatchCount != null && rewatchCount < 0) ||
        (priority != null && (priority < 1 || priority > 3)) ||
        (notes != null && notes.length > 500)) {
      animeError = 'Check rewatch count, priority, and notes (maximum 500 characters).';
      notifyListeners();
      return;
    }

    final currentLibraryEntry = _animeLibraryEntriesById[animeId];

    if ((startedAt != null && clearStartedAt) ||
        (completedAt != null && clearCompletedAt)) {
      animeError = 'Choose a date or clear it, not both.';
      notifyListeners();
      return;
    }

    final effectiveStartDate = clearStartedAt
        ? null
        : startedAt ??
            DateTime.tryParse(
              currentLibraryEntry?['started_at']?.toString() ?? '',
            );
    final effectiveCompletionDate = clearCompletedAt
        ? null
        : completedAt ??
            DateTime.tryParse(
              currentLibraryEntry?['completed_at']?.toString() ?? '',
            );

    if (effectiveStartDate != null &&
        effectiveCompletionDate != null &&
        effectiveStartDate.isAfter(effectiveCompletionDate)) {
      animeError = 'Start date cannot be after completion date.';
      notifyListeners();
      return;
    }

    if ((clearTotalEpisodes && totalEpisodes != null) ||
        (clearPersonalRating && personalRating != null)) {
      animeError = 'Choose a value or clear it, not both.';
      notifyListeners();
      return;
    }

    final currentTotal = currentLibraryEntry?['total_episodes'];
    final currentProgress = currentLibraryEntry?['episodes_watched'];

    final effectiveTotal = clearTotalEpisodes
        ? null
        : totalEpisodes ??
            (currentTotal is num ? currentTotal.toInt() : null);
    final effectiveProgress =
        episodesWatched ?? (currentProgress is int ? currentProgress : 0);

    if (effectiveTotal != null && effectiveProgress > effectiveTotal) {
      animeError = 'Watched episodes cannot exceed the total episode count.';
      notifyListeners();
      return;
    }

    final updates = <String, dynamic>{};
    if (status != null) updates['status'] = status;
    if (episodesWatched != null) {
      updates['episodes_watched'] = episodesWatched;
    }
    if (totalEpisodes != null || clearTotalEpisodes) {
      updates['total_episodes'] =
          clearTotalEpisodes ? null : totalEpisodes;
    }
    if (personalRating != null || clearPersonalRating) {
      updates['personal_rating'] =
          clearPersonalRating ? null : personalRating;
    }
    if (rewatchCount != null) updates['rewatch_count'] = rewatchCount;
    if (priority != null) updates['priority'] = priority;
    if (notes != null) {
      updates['notes'] = notes.trim().isEmpty ? null : notes.trim();
    }

    final today = DateTime.now().toIso8601String().split('T').first;
    var effectiveStatus = resolveAnimeLibraryStatus(
      currentStatus: currentLibraryEntry?['status']?.toString(),
      requestedStatus: status,
      progress: effectiveProgress,
      total: effectiveTotal,
      progressChanged: episodesWatched != null,
      totalChanged: totalEpisodes != null || clearTotalEpisodes,
    );

    if (effectiveStatus != currentLibraryEntry?['status']) {
      updates['status'] = effectiveStatus;
    }

    final shouldUpdateAutomaticDates =
        status != null ||
        episodesWatched != null ||
        effectiveStatus != currentLibraryEntry?['status'];

    if (shouldUpdateAutomaticDates) {
      if ((effectiveStatus == 'watching' ||
              effectiveStatus == 'completed') &&
          currentLibraryEntry?['started_at'] == null &&
          currentLibraryEntry?['completed_at'] == null) {
        updates['started_at'] = today;
      }

      if (effectiveStatus == 'completed') {
        if (currentLibraryEntry?['completed_at'] == null) {
          updates['completed_at'] = today;
        }
      } else if (status != null ||
          effectiveStatus != currentLibraryEntry?['status']) {
        updates['completed_at'] = null;
      }
    }

    if (startedAt != null || clearStartedAt) {
      updates['started_at'] =
          clearStartedAt ? null : startedAt!.toIso8601String().split('T').first;
    }
    if (completedAt != null || clearCompletedAt) {
      updates['completed_at'] = clearCompletedAt
          ? null
          : completedAt!.toIso8601String().split('T').first;
    }

    final savedStartDate = DateTime.tryParse(
      (updates.containsKey('started_at')
              ? updates['started_at']
              : currentLibraryEntry?['started_at'])
          ?.toString() ?? '',
    );
    final savedCompletionDate = DateTime.tryParse(
      (updates.containsKey('completed_at')
              ? updates['completed_at']
              : currentLibraryEntry?['completed_at'])
          ?.toString() ?? '',
    );

    if (savedStartDate != null &&
        savedCompletionDate != null &&
        savedStartDate.isAfter(savedCompletionDate)) {
      animeError = 'Start date cannot be after completion date.';
      notifyListeners();
      return;
    }

    if (updates.isEmpty) return;

    final expectedUserId = userId;

    try {
      final response = await SupabaseService.client
          .from('anime_library')
          .update(updates)
          .eq('anime_id', numericId)
          .eq('user_id', expectedUserId)
          .select('id')
          .maybeSingle();

      if (!_isCurrentLibraryUser(expectedUserId)) return;

      if (response == null) {
        animeError = 'Anime not found in your library. Reload and try again.';
        notifyListeners();
        return;
      }

      final entry = _animeLibraryEntriesById[animeId];
      if (entry != null) entry.addAll(updates);

      animeError = '';
    } catch (_) {
      if (!_isCurrentLibraryUser(expectedUserId)) return;
      animeError = 'Could not update your anime progress. Please try again.';
    }

    if (_isCurrentLibraryUser(expectedUserId)) {
      notifyListeners();
    }
  }

  Future<void> markEpisodeWatched({
    required String animeId,
    required int episodeNumber,
  }) async {
    final entry = _animeLibraryEntriesById[animeId];
    final libraryId = entry?['id']?.toString();

    if (!SupabaseService.isInitialized ||
        libraryId == null || libraryId.isEmpty || userId.isEmpty) {
      animeError = 'Add this anime to your library first.';
      notifyListeners();
      return;
    }

    if (episodeNumber <= 0) {
      animeError = 'Episode number must be greater than zero.';
      notifyListeners();
      return;
    }

    final total = entry?['total_episodes'];
    if (total is num && episodeNumber > total) {
      animeError = 'Episode number exceeds the total episode count.';
      notifyListeners();
      return;
    }

    final expectedUserId = userId;

    try {
      animeError = '';
      await SupabaseService.client.from('anime_episode_history').upsert(
        {
          'library_id': libraryId,
          'episode_number': episodeNumber,
        },
        onConflict: 'library_id,episode_number',
        ignoreDuplicates: true,
      );

      if (!_isCurrentLibraryUser(expectedUserId)) return;

      final currentProgress = entry?['episodes_watched'];
      final progress =
          currentProgress is num ? currentProgress.toInt() : 0;

      if (episodeNumber > progress) {
        await updateAnimeLibraryEntry(
          animeId: animeId,
          episodesWatched: episodeNumber,
        );
      } else {
        animeError = '';
        notifyListeners();
      }
    } catch (_) {
      if (!_isCurrentLibraryUser(expectedUserId)) return;
      animeError = 'Could not record this episode. Please try again.';
      notifyListeners();
    }
  }

  Future<void> markNextEpisodeWatched(String animeId) async {
    final entry = _animeLibraryEntriesById[animeId];
    if (entry == null) {
      animeError = 'Add this anime to your library first.';
      notifyListeners();
      return;
    }

    final current = entry['episodes_watched'];
    final nextEpisode = (current is num ? current.toInt() : 0) + 1;
    await markEpisodeWatched(
      animeId: animeId,
      episodeNumber: nextEpisode,
    );
  }

  Future<void> markChapterRead({
    required String mangaId,
    required int chapterNumber,
  }) async {
    final entry = _mangaLibraryEntriesById[mangaId];
    final libraryId = entry?['id']?.toString();

    if (!SupabaseService.isInitialized ||
        libraryId == null || libraryId.isEmpty || userId.isEmpty) {
      mangaError = 'Add this manga to your library first.';
      notifyListeners();
      return;
    }

    if (chapterNumber <= 0) {
      mangaError = 'Chapter number must be greater than zero.';
      notifyListeners();
      return;
    }

    final total = entry?['total_chapters'];
    if (total is num && chapterNumber > total) {
      mangaError = 'Chapter number exceeds the total chapter count.';
      notifyListeners();
      return;
    }

    final expectedUserId = userId;

    try {
      mangaError = '';
      await SupabaseService.client.from('manga_chapter_history').upsert(
        {
          'library_id': libraryId,
          'chapter_number': chapterNumber,
        },
        onConflict: 'library_id,chapter_number',
        ignoreDuplicates: true,
      );

      if (!_isCurrentLibraryUser(expectedUserId)) return;

      final currentProgress = entry?['chapters_read'];
      final progress =
          currentProgress is num ? currentProgress.toInt() : 0;

      if (chapterNumber > progress) {
        await updateMangaLibraryEntry(
          mangaId: mangaId,
          chaptersRead: chapterNumber,
        );
      } else {
        mangaError = '';
        notifyListeners();
      }
    } catch (_) {
      if (!_isCurrentLibraryUser(expectedUserId)) return;
      mangaError = 'Could not record this chapter. Please try again.';
      notifyListeners();
    }
  }

  Future<void> markNextChapterRead(String mangaId) async {
    final entry = _mangaLibraryEntriesById[mangaId];
    if (entry == null) {
      mangaError = 'Add this manga to your library first.';
      notifyListeners();
      return;
    }

    final current = entry['chapters_read'];
    final nextChapter = (current is num ? current.toInt() : 0) + 1;
    await markChapterRead(
      mangaId: mangaId,
      chapterNumber: nextChapter,
    );
  }

  Future<Map<String, dynamic>?> createIntegratedWatchRoom({
    required String roomName,
    required String provider,
    required String providerUserId,
    required String animeId,
    required String animeTitle,
    required int episodeNumber,
    required String streamUrl,
  }) async {
    roomError = '';
    try {
      final uri = Uri.tryParse(streamUrl.trim());
      if (uri == null || !['http', 'https'].contains(uri.scheme) || !uri.hasAuthority) {
        throw const ApiException('Enter a valid public HTTP(S) episode stream URL.');
      }
      final normalizedProvider = provider.toLowerCase();
      final numericProviderId = int.tryParse(providerUserId.trim());
      final numericAnimeId = int.tryParse(animeId.trim());
      if (numericProviderId == null || numericAnimeId == null) {
        throw const ApiException('Provider user ID and anime ID must be numeric.');
      }
      if (episodeNumber < 1) {
        throw const ApiException('Episode number must be at least 1.');
      }

      // The server keeps the Watchium API secret off the Android client.
      final external = await api.post('/api/watchium/rooms', body: {
        'provider': normalizedProvider,
        'providerUserId': '$numericProviderId',
        'username': username,
        'avatarUrl': avatarUrl,
        'content': {
          'animeId': '$numericAnimeId',
          'animeTitle': animeTitle.trim(),
          'episodeNumber': episodeNumber,
          if (normalizedProvider == 'anilist') 'anilistId': numericAnimeId,
          if (normalizedProvider == 'mal') 'malId': numericAnimeId,
          if (normalizedProvider == 'simkl') 'simklId': numericAnimeId,
          'availableServers': [
            {
              'serverId': 'anime-friends-stream',
              'serverName': 'Selected episode stream',
              'quality': 'Source',
              'type': 'other',
              'url': uri.toString(),
              'originalUrl': uri.toString(),
            }
          ],
        },
      });

      final deepLink = external['deepLink']?.toString() ?? '';
      final watchiumCode = external['code']?.toString() ?? '';
      if (deepLink.isEmpty || watchiumCode.isEmpty) {
        throw const ApiException('Watchium did not return a room code and AnymeX link.');
      }

      // Create the Anime Friends social room and attach the AnymeX room details.
      final social = await api.post('/api/watch/rooms', body: {
        'name': roomName.trim(),
        'animeTitle': animeTitle.trim(),
        'episodeNumber': episodeNumber,
        'watchiumCode': watchiumCode,
        'anymexDeepLink': deepLink,
      });
      final room = social['room'];
      if (room is Map<String, dynamic>) {
        _rooms.insert(0, WatchRoom.fromJson(room));
      }
      roomError = '';
      notifyListeners();
      return {
        'room': room,
        'watchiumCode': watchiumCode,
        'deepLink': deepLink,
      };
    } on ApiException catch (error) {
      roomError = error.message;
    } catch (_) {
      roomError = 'Could not create the integrated Watch Together room.';
    }
    notifyListeners();
    return null;
  }

  Future<void> createRoom(String name) async {
    try {
      final response = await api.post('/api/watch/rooms', body: {'name': name.trim()});
      final room = response['room'];
      if (room is Map<String, dynamic>) {
        _rooms.insert(0, WatchRoom.fromJson(room));
      }
      roomError = '';
    } on ApiException catch (error) {
      roomError = error.message;
    }
    notifyListeners();
  }

  Future<Map<String, dynamic>?> joinRoom(String code) async {
    try {
      return await api.post('/api/watch/rooms/${Uri.encodeComponent(code.trim())}/join');
    } on ApiException catch (error) {
      roomError = error.message;
      notifyListeners();
      return null;
    }
  }

  Future<bool> openWatchRoomChat(String code, String roomId) async {
    roomChatError = '';
    activeRoomId = roomId;
    roomChatMessages.clear();
    try {
      // Join the live channel before loading history so new messages are not
      // missed between the history request and Socket.IO subscription.
      if (_socket == null || !_socket!.connected) {
        roomChatError = 'Live connection unavailable. Reconnect to use live room chat.';
      } else {
        _socket!.emit('watch:join', {'code': code});
      }
      final response = await api.get('/api/watch/rooms/${Uri.encodeComponent(code)}/messages');
      for (final item in (response['messages'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()) {
        if (!roomChatMessages.any((message) => message['id'] == item['id'])) {
          roomChatMessages.add(item);
        }
      }
      roomChatRevision++;
      notifyListeners();
      return true;
    } on ApiException catch (error) {
      roomChatError = error.message;
      notifyListeners();
      return false;
    }
  }

  Future<bool> sendWatchRoomMessage(String code, String text) async {
    final messageText = text.trim();
    if (messageText.isEmpty) return false;
    if (_socket == null || !_socket!.connected) {
      roomChatError = 'Live connection is unavailable. Message was not sent.';
      notifyListeners();
      return false;
    }
    final completer = Completer<bool>();
    try {
      _socket!.emitWithAck('watch:chat', {'code': code, 'text': messageText},
          ack: (dynamic response) {
        if (response is Map && response['ok'] == true && response['message'] is Map) {
          final message = Map<String, dynamic>.from(response['message'] as Map);
          if (!roomChatMessages.any((item) => item['id'] == message['id'])) {
            roomChatMessages.add(message);
            roomChatRevision++;
          }
          roomChatError = '';
          notifyListeners();
          if (!completer.isCompleted) completer.complete(true);
        } else {
          roomChatError = response is Map
              ? '${response['message'] ?? 'Could not send room message.'}'
              : 'Could not send room message.';
          notifyListeners();
          if (!completer.isCompleted) completer.complete(false);
        }
      });
      return await completer.future.timeout(const Duration(seconds: 12), onTimeout: () {
        roomChatError = 'The server did not confirm the message. Check your connection.';
        notifyListeners();
        return false;
      });
    } catch (_) {
      roomChatError = 'Could not send room message.';
      notifyListeners();
      return false;
    }
  }


  Future<bool> uploadProfileAvatar({
    required Uint8List bytes,
    required String fileExtension,
    required String contentType,
  }) async {
    authError = '';
    final expectedUserId = userId;

    if (!SupabaseService.isInitialized ||
        expectedUserId.isEmpty ||
        !_isCurrentLibraryUser(expectedUserId)) {
      authError = 'Please sign in before uploading a profile picture.';
      notifyListeners();
      return false;
    }

    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      authError = 'Choose an image smaller than 5 MB.';
      notifyListeners();
      return false;
    }

    final extension = fileExtension.toLowerCase().replaceFirst('.', '');
    const allowedTypes = {
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'webp': 'image/webp',
    };

    if (!allowedTypes.containsKey(extension) ||
        allowedTypes[extension] != contentType.toLowerCase()) {
      authError = 'Choose a JPG, PNG or WEBP image.';
      notifyListeners();
      return false;
    }

    final objectPath =
        '$expectedUserId/${DateTime.now().microsecondsSinceEpoch}.$extension';
    final storage = SupabaseService.client.storage.from('profile-avatars');

    try {
      await storage.uploadBinary(
        objectPath,
        bytes,
        fileOptions: FileOptions(
          contentType: contentType.toLowerCase(),
          upsert: false,
        ),
      );

      if (!_isCurrentLibraryUser(expectedUserId)) {
        try {
          await storage.remove([objectPath]);
        } catch (_) {
          // Best-effort cleanup after an account switch.
        }
        return false;
      }

      final publicUrl = storage.getPublicUrl(objectPath);
      final updated = await SupabaseService.client
          .from('profiles')
          .update({'avatar_url': publicUrl})
          .eq('id', expectedUserId)
          .select('id, username, display_name, bio, avatar_url, is_profile_complete')
          .single();

      if (!_isCurrentLibraryUser(expectedUserId)) return false;

      _applyUser(Map<String, dynamic>.from(updated));
      authError = '';
      notifyListeners();
      return true;
    } catch (_) {
      if (_isCurrentLibraryUser(expectedUserId)) {
        authError = 'Could not upload your profile picture. Please try again.';
        notifyListeners();
      }
      return false;
    }
  }

  Future<bool> setProfileAvatarUrl(String imageUrl) async {
    authError = '';
    final expectedUserId = userId;

    if (!SupabaseService.isInitialized ||
        expectedUserId.isEmpty ||
        !_isCurrentLibraryUser(expectedUserId)) {
      authError = 'Please sign in before editing your profile.';
      notifyListeners();
      return false;
    }

    final uri = Uri.tryParse(imageUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        !uri.host.endsWith('.anilist.co') ||
        !uri.path.startsWith('/file/anilistcdn/character/')) {
      authError = 'Choose a valid AniList character portrait.';
      notifyListeners();
      return false;
    }

    try {
      final updated = await SupabaseService.client
          .from('profiles')
          .update({'avatar_url': uri.toString()})
          .eq('id', expectedUserId)
          .select('id, username, display_name, bio, avatar_url, is_profile_complete')
          .single();

      if (!_isCurrentLibraryUser(expectedUserId)) return false;

      _applyUser(Map<String, dynamic>.from(updated));
      authError = '';
      notifyListeners();
      return true;
    } catch (_) {
      if (_isCurrentLibraryUser(expectedUserId)) {
        authError = 'Could not update your character avatar. Please try again.';
        notifyListeners();
      }
      return false;
    }
  }

  Future<bool> removeProfileAvatar() async {
    authError = '';
    final expectedUserId = userId;

    if (!SupabaseService.isInitialized ||
        expectedUserId.isEmpty ||
        !_isCurrentLibraryUser(expectedUserId)) {
      authError = 'Please sign in before editing your profile.';
      notifyListeners();
      return false;
    }

    try {
      final updated = await SupabaseService.client
          .from('profiles')
          .update({'avatar_url': null})
          .eq('id', expectedUserId)
          .select('id, username, display_name, bio, avatar_url, is_profile_complete')
          .single();

      if (!_isCurrentLibraryUser(expectedUserId)) return false;

      _applyUser(Map<String, dynamic>.from(updated));
      authError = '';
      notifyListeners();
      return true;
    } catch (_) {
      if (_isCurrentLibraryUser(expectedUserId)) {
        authError = 'Could not remove your profile picture. Please try again.';
        notifyListeners();
      }
      return false;
    }
  }

  Future<bool> updateProfile({
    required String newUsername,
    required String newDisplayName,
    required String newBio,
  }) async {
    authError = '';
    final expectedUserId = userId;

    final normalizedUsername = newUsername.trim().toLowerCase();
    final normalizedDisplayName = newDisplayName.trim();
    final normalizedBio = newBio.trim();

    if (!RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(normalizedUsername)) {
      authError =
          'Username must be 3–24 characters using letters, numbers or underscores.';
      notifyListeners();
      return false;
    }

    if (normalizedDisplayName.length > 40) {
      authError = 'Display name cannot exceed 40 characters.';
      notifyListeners();
      return false;
    }

    if (normalizedBio.length > 150) {
      authError = 'Bio cannot exceed 150 characters.';
      notifyListeners();
      return false;
    }

    if (!SupabaseService.isInitialized ||
        expectedUserId.isEmpty ||
        !_isCurrentLibraryUser(expectedUserId)) {
      authError = 'Please sign in before editing your profile.';
      notifyListeners();
      return false;
    }

    try {
      final updated = await SupabaseService.client
          .from('profiles')
          .update({
            'username': normalizedUsername,
            'display_name': normalizedDisplayName.isEmpty
                ? null
                : normalizedDisplayName,
            'bio': normalizedBio,
          })
          .eq('id', expectedUserId)
          .select('id, username, display_name, bio, avatar_url, is_profile_complete')
          .single();

      if (!_isCurrentLibraryUser(expectedUserId)) return false;

      _applyUser(Map<String, dynamic>.from(updated));
      authError = '';
      notifyListeners();
      return true;
    } catch (error) {
      if (!_isCurrentLibraryUser(expectedUserId)) return false;
      final message = error.toString();

      if (message.contains('23505') ||
          message.contains('profiles_username_lower_unique')) {
        authError = 'That username is already taken.';
      } else {
        authError = 'Could not update your profile. Please try again.';
      }

      notifyListeners();
      return false;
    }
  }

  Future<String> _getOrCreateConversationId(String otherUserId) async {
    final currentId = SupabaseService.currentUser?.id ?? userId;

    if (currentId.isEmpty || otherUserId.isEmpty || currentId == otherUserId) {
      throw StateError('Invalid conversation participant.');
    }

    final result = await SupabaseService.client.rpc(
      'get_or_create_direct_conversation',
      params: {'p_other_user_id': otherUserId},
    );

    final conversationId = result?.toString() ?? '';
    if (conversationId.isEmpty) {
      throw StateError('Could not create or find this conversation.');
    }

    return conversationId;
  }

  Future<List<Map<String, dynamic>>> loadMessages(String otherUserId) async {
    try {
      final client = SupabaseService.client;
      final conversationId =
          await _getOrCreateConversationId(otherUserId);
      final currentId = SupabaseService.currentUser?.id ?? userId;
      String? otherAvatarUrl;
      try {
        final otherProfile = await client
            .from('profiles')
            .select('avatar_url')
            .eq('id', otherUserId)
            .maybeSingle();
        otherAvatarUrl = otherProfile?['avatar_url']?.toString();
      } catch (_) {
        // Avatar loading must not prevent messages from loading.
        otherAvatarUrl = null;
      }

      final response = await client
          .from('messages')
          .select('id,sender_id,body,created_at,read_at')
          .eq('conversation_id', conversationId)
          .order('created_at', ascending: true);

      authError = '';

      return response.whereType<Map<String, dynamic>>().map((message) {
        return {
          'id': message['id'],
          'fromUserId': message['sender_id'],
          'avatarUrl': message['sender_id'] == currentId
              ? avatarUrl
              : otherAvatarUrl,
          'text': message['body'],
          'createdAt': message['created_at'],
          'readAt': message['read_at'],
        };
      }).toList();
    } catch (_) {
      authError = 'Could not load messages. Check your connection and try again.';
      notifyListeners();
      return [];
    }
  }

  Future<bool> sendMessage(String otherUserId, String text) async {
    final content = text.trim();
    if (content.isEmpty || content.length > 4000) return false;

    try {
      final currentId = SupabaseService.currentUser?.id ?? userId;
      if (currentId.isEmpty) {
        throw StateError('You must be signed in.');
      }

      final conversationId =
          await _getOrCreateConversationId(otherUserId);

      await SupabaseService.client.from('messages').insert({
        'conversation_id': conversationId,
        'sender_id': currentId,
        'body': content,
      });

      authError = '';
      await _loadChats();
      chatEventRevision++;
      notifyListeners();
      return true;
    } catch (_) {
      authError = 'Could not send your message. Check that you are friends and try again.';
      notifyListeners();
      return false;
    }
  }

  Future<void> markConversationRead(String otherUserId) async {
    try {
      final client = SupabaseService.client;
      final currentId = SupabaseService.currentUser?.id ?? userId;
      if (currentId.isEmpty) return;

      final conversationId =
          await _getOrCreateConversationId(otherUserId);

      await client
          .from('messages')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('conversation_id', conversationId)
          .neq('sender_id', currentId)
          .isFilter('read_at', null);

      await _loadChats();
      notifyListeners();
    } catch (_) {
      // Read receipts are best-effort.
    }
  }

  Future<void> signOut() async {
    _googleSignInPending = false;
    await _stopSocialRealtime();
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;

    authError = '';
    authMessage = '';

    await _fcmRegistrationTask;
    await _removeFcmToken();

    try {
      if (SupabaseService.isInitialized) {
        await SupabaseService.instance.signOut();

        if (SupabaseService.currentUser != null) {
          authError = 'Your online session is still active. Please try signing out again.';
          notifyListeners();
          return;
        }
      }
    } catch (_) {
      if (SupabaseService.isInitialized &&
          SupabaseService.currentUser != null) {
        authError = 'Could not sign out of your online account. Please try again.';
        notifyListeners();
        return;
      }
    }

    var legacySessionError = '';
    try {
      await api.clearSession();
    } catch (_) {
      legacySessionError = 'Could not clear the previous app session.';
    }

    isAuthenticated = false;
    needsProfileRecovery = false;

    // Clear account-specific state after successful sign-out.
    userId = '';
    username = 'Anime Friend';
    displayName = '';
    handle = '@animefriend';
    bio = '';
    avatarUrl = null;
    isProfileComplete = true;

    authError = legacySessionError;
    authMessage = '';
    feedError = '';
    animeError = '';
    mangaError = '';
    roomError = '';
    roomChatError = '';
    realtimeError = '';
    friendError = '';
    activeRoomId = '';
    roomChatMessages.clear();
    _posts.clear();
    _commentsByPost.clear();
    commentError = '';
    _anime.clear();
    _watchlist.clear();
    _libraryIdsByTitle.clear();
    _animeLibraryEntriesById.clear();
    _mangaLibraryEntriesById.clear();
    _rooms.clear();
    _conversations.clear();
    _friends.clear();
    _friendRequests.clear();
    _newsItems.clear();

    // Invalidate pending notification requests before clearing account state.
    _notificationRequestGeneration++;
    notificationsLoading = false;
    notificationError = '';
    _notifications.clear();

    _notificationNewsRequestGeneration++;
    _notificationNewsItems.clear();
    notificationNewsLoading = false;
    notificationNewsError = '';

    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_fcmTokenSubscription?.cancel());
    unawaited(_authStateSubscription?.cancel());
    _authStateSubscription = null;
    _fcmTokenSubscription = null;
    unawaited(_stopSocialRealtime());
    _socket?.dispose();
    _newsService.dispose();
    api.dispose();
    super.dispose();
  }
}

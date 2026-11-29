import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:anime_friends/core/network/api_client.dart';
import 'package:anime_friends/core/state/app_state.dart';
import 'package:anime_friends/main.dart';
import 'package:flutter/material.dart';
import 'package:anime_friends/features/library/presentation/screens/library_screen.dart';

class _FakeHttpClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    throw StateError(
      'Unexpected HTTP request in widget test: '
      '${request.method} ${request.url}',
    );
  }

  @override
  void close() {}
}

void main() {
  testWidgets('Sign-in screen displays email authentication', (tester) async {
    final testApi = AnimeFriendsApi(
      client: _FakeHttpClient(),
      storage: const FlutterSecureStorage(),
    );

    final testState = AppState(api: testApi)
      ..isInitializing = false;

    addTearDown(testState.dispose);

    await tester.pumpWidget(
      AnimeFriendsApp(appState: testState),
    );

    await tester.pumpAndSettle();

    expect(find.text('Anime Friends'), findsOneWidget);
    expect(find.text('Your anime community starts here.'), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('New here? Create an account'), findsOneWidget);
  });

  testWidgets('Registration screen displays required account fields', (
    tester,
  ) async {
    final testApi = AnimeFriendsApi(
      client: _FakeHttpClient(),
      storage: const FlutterSecureStorage(),
    );

    final testState = AppState(api: testApi)
      ..isInitializing = false;

    addTearDown(testState.dispose);

    await tester.pumpWidget(
      AnimeFriendsApp(appState: testState),
    );

    await tester.pumpAndSettle();

    final registrationLink = find.text('New here? Create an account');
    await tester.ensureVisible(registrationLink);
    await tester.tap(registrationLink);
    await tester.pumpAndSettle();

    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Display name (optional)'), findsOneWidget);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(4));
    expect(find.text('Create account'), findsNWidgets(2));
    expect(find.text('Already have an account? Sign in'), findsOneWidget);
    expect(find.text('Forgot password?'), findsNothing);
  });

  testWidgets('Profile recovery screen offers retry and sign out', (
    tester,
  ) async {
    final testApi = AnimeFriendsApi(
      client: _FakeHttpClient(),
      storage: const FlutterSecureStorage(),
    );

    final testState = AppState(api: testApi)
      ..isInitializing = false
      ..needsProfileRecovery = true
      ..authError = 'Your profile could not be loaded.';

    addTearDown(testState.dispose);

    await tester.pumpWidget(
      AnimeFriendsApp(appState: testState),
    );
    await tester.pumpAndSettle();

    expect(find.text('Restore your account'), findsOneWidget);
    expect(find.text('Your profile could not be loaded.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);

    expect(find.text('Email address'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('Invalid email is rejected on sign-in', (tester) async {
    final testApi = AnimeFriendsApi(
      client: _FakeHttpClient(),
      storage: const FlutterSecureStorage(),
    );

    final testState = AppState(api: testApi)..isInitializing = false;
    addTearDown(testState.dispose);

    await tester.pumpWidget(AnimeFriendsApp(appState: testState));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'invalid-email');
    await tester.enterText(find.byType(TextField).at(1), 'ExamplePassword123');

    final signInButton = find.widgetWithText(ElevatedButton, 'Sign in');
    await tester.ensureVisible(signInButton);
    await tester.tap(signInButton);
    await tester.pump();

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(testState.isBusy, isFalse);
  });
  testWidgets('Invalid username is rejected during registration', (
    tester,
  ) async {
    final testApi = AnimeFriendsApi(
      client: _FakeHttpClient(),
      storage: const FlutterSecureStorage(),
    );

    final testState = AppState(api: testApi)..isInitializing = false;
    addTearDown(testState.dispose);

    await tester.pumpWidget(AnimeFriendsApp(appState: testState));
    await tester.pumpAndSettle();

    final registrationLink = find.text('New here? Create an account');
    await tester.ensureVisible(registrationLink);
    await tester.tap(registrationLink);
    await tester.pumpAndSettle();

    final usernameField = find.byType(TextField).at(0);
    final emailField = find.byType(TextField).at(2);
    final passwordField = find.byType(TextField).at(3);

    await tester.ensureVisible(usernameField);
    await tester.enterText(usernameField, 'ab');
    await tester.ensureVisible(emailField);
    await tester.enterText(emailField, 'user@example.com');
    await tester.ensureVisible(passwordField);
    await tester.enterText(passwordField, 'ExamplePassword123');

    final createButton = find.widgetWithText(ElevatedButton, 'Create account');
    await tester.ensureVisible(createButton);
    await tester.tap(createButton);
    await tester.pump();

    expect(
      find.text(
        'Username must be 3–24 characters: lowercase letters, numbers or underscores.',
      ),
      findsOneWidget,
    );
    expect(testState.isBusy, isFalse);
  });

  testWidgets('Invalid email is rejected for password reset', (tester) async {
    final testApi = AnimeFriendsApi(
      client: _FakeHttpClient(),
      storage: const FlutterSecureStorage(),
    );

    final testState = AppState(api: testApi)..isInitializing = false;
    addTearDown(testState.dispose);

    await tester.pumpWidget(AnimeFriendsApp(appState: testState));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'invalid-email');

    final resetButton = find.text('Forgot password?');
    await tester.ensureVisible(resetButton);
    await tester.tap(resetButton);
    await tester.pump();

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(testState.isBusy, isFalse);
  });

  testWidgets('Google sign-in button is displayed', (tester) async {
    final testApi = AnimeFriendsApi(
      client: _FakeHttpClient(),
      storage: const FlutterSecureStorage(),
    );

    final testState = AppState(api: testApi)
      ..isInitializing = false;

    addTearDown(testState.dispose);

    await tester.pumpWidget(AnimeFriendsApp(appState: testState));
    await tester.pumpAndSettle();

    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('OR CONTINUE WITH EMAIL'), findsOneWidget);
  });

  testWidgets('Incomplete authenticated profile opens profile setup', (
    tester,
  ) async {
    final testApi = AnimeFriendsApi(
      client: _FakeHttpClient(),
      storage: const FlutterSecureStorage(),
    );

    final testState = AppState(api: testApi)
      ..isInitializing = false
      ..isAuthenticated = true
      ..isProfileComplete = false
      ..userId = 'test-user'
      ..username = 'user_test'
      ..displayName = 'Test User';

    addTearDown(testState.dispose);

    await tester.pumpWidget(AnimeFriendsApp(appState: testState));
    await tester.pumpAndSettle();

    expect(find.text('Make it yours'), findsOneWidget);
    expect(find.text('Finish profile'), findsOneWidget);
    expect(find.text('Welcome back'), findsNothing);
  });

  testWidgets('Profile setup rejects an invalid username', (tester) async {
    final testApi = AnimeFriendsApi(
      client: _FakeHttpClient(),
      storage: const FlutterSecureStorage(),
    );

    final testState = AppState(api: testApi)
      ..isInitializing = false
      ..isAuthenticated = true
      ..isProfileComplete = false
      ..userId = 'test-user';

    addTearDown(testState.dispose);

    await tester.pumpWidget(AnimeFriendsApp(appState: testState));
    await tester.pumpAndSettle();

    final usernameField = find.byType(TextField).first;
    await tester.ensureVisible(usernameField);
    await tester.enterText(usernameField, 'ab');

    final finishButton = find.text('Finish profile');
    await tester.ensureVisible(finishButton);
    await tester.tap(finishButton);
    await tester.pump();

    expect(
      find.text(
        'Choose a username with 3–24 lowercase letters, numbers or underscores.',
      ),
      findsOneWidget,
    );
    expect(testState.isProfileComplete, isFalse);
  });


  testWidgets('Library statistics calculate anime and manga totals', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LibraryStatistics(
            anime: [
              {
                'status': 'watching',
                'episodes_watched': 12,
                'rewatch_count': 1,
                'personal_rating': 8,
              },
              {
                'status': 'completed',
                'episodes_watched': 24,
                'rewatch_count': 2,
                'personal_rating': 10,
              },
            ],
            manga: [
              {
                'status': 'reading',
                'chapters_read': 30,
                'reread_count': 1,
                'personal_rating': 6,
              },
              {
                'status': 'completed',
                'chapters_read': 10,
                'reread_count': 0,
              },
            ],
          ),
        ),
      ),
    );

    expect(
      find.text('2 active · 2 completed · 36 episodes · 40 chapters'),
      findsOneWidget,
    );

    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();

    expect(find.text('Watching / Reading'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Episodes watched'), findsOneWidget);
    expect(find.text('Chapters read'), findsOneWidget);
    expect(find.text('Average rating'), findsOneWidget);
    expect(find.text('Rewatches / Rereads'), findsOneWidget);

    expect(find.text('36'), findsOneWidget);
    expect(find.text('40'), findsOneWidget);
    expect(find.text('8.0'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
  });

  testWidgets('Library statistics handle an empty library', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LibraryStatistics(
            anime: [],
            manga: [],
          ),
        ),
      ),
    );

    expect(
      find.text('0 active · 0 completed · 0 episodes · 0 chapters'),
      findsOneWidget,
    );

    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();

    expect(find.text('—'), findsOneWidget);
    expect(find.text('Watching / Reading'), findsOneWidget);
  });

}

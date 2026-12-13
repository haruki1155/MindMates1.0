import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart' show UserCredential;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/app.dart';
import 'package:mind_mates/app_bootstrap.dart';
import 'package:mind_mates/features/authentication/screens/login_screen.dart';
import 'package:mind_mates/features/authentication/screens/student_set_password_page.dart';
import 'package:mind_mates/features/mind_aid/widgets/mind_aid_launcher_overlay.dart';
import 'package:mind_mates/features/splash/screens/splash_screen.dart';
import 'package:mind_mates/models/profile_roles.dart';
import 'package:mind_mates/models/user_model.dart';
import 'package:mind_mates/providers/assessment_provider.dart';
import 'package:mind_mates/providers/auth_provider.dart';
import 'package:mind_mates/providers/user_provider.dart';
import 'package:mind_mates/repositories/assessment_repository.dart';
import 'package:mind_mates/repositories/auth_repository.dart';
import 'package:mind_mates/repositories/user_repository.dart';
import 'package:mind_mates/routes/route_generator.dart';
import 'package:mind_mates/routes/route_names.dart';
import 'package:mind_mates/services/auth/auth_service.dart';
import 'package:provider/provider.dart';

void main() {
  test('AndroidManifest enables Flutter deep linking for mindmate://open/student/set-password', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();

    expect(manifest, contains('android:name="flutter_deeplinking_enabled"'));
    expect(manifest, contains('android:value="true"'));
    expect(manifest, contains('android.intent.action.VIEW'));
    expect(manifest, contains('android.intent.category.DEFAULT'));
    expect(manifest, contains('android.intent.category.BROWSABLE'));
    expect(manifest, contains('android:scheme="mindmate"'));
    expect(manifest, contains('android:host="open"'));
    expect(manifest, contains('android:pathPrefix="/student/set-password"'));
  });

  group('RouteGenerator deep links', () {
    testWidgets(
      'generateInitialRoutes builds [LoginScreen, StudentSetPasswordPage] for cold-start custom scheme and path URIs',
      (tester) async {
        for (final initialRoute in [
          'mindmate://open/student/set-password?id=2021-00123',
          '/student/set-password?id=2021-00123',
          '/student/set-password/?id=2021-00123',
        ]) {
          final routes = RouteGenerator.generateInitialRoutes(initialRoute);
          expect(routes, hasLength(2));
          expect(routes[0].settings.name, RouteNames.login);
          expect(routes[1].settings.name, initialRoute);

          late Widget firstWidget;
          late Widget secondWidget;
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) {
                  firstWidget = (routes[0] as MaterialPageRoute).builder(context);
                  secondWidget = (routes[1] as MaterialPageRoute).builder(context);
                  return const SizedBox.shrink();
                },
              ),
            ),
          );
          expect(firstWidget, isA<LoginScreen>());
          expect(secondWidget, isA<StudentSetPasswordPage>());
          final page = secondWidget as StudentSetPasswordPage;
          expect(page.initialStudentId, '2021-00123');
          expect(page.onPasswordSet, isNotNull);
        }
      },
    );

    testWidgets(
      'generateInitialRoutes falls back to [SplashScreen] for normal and unrecognized startup routes',
      (tester) async {
        for (final initialRoute in [RouteNames.splash, '/unknown-route', '']) {
          final routes = RouteGenerator.generateInitialRoutes(initialRoute);
          expect(routes, hasLength(1));
          expect(routes.single.settings.name, RouteNames.splash);

          late Widget rootWidget;
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) {
                  rootWidget = (routes.single as MaterialPageRoute).builder(
                    context,
                  );
                  return const SizedBox.shrink();
                },
              ),
            ),
          );
          expect(rootWidget, isA<SplashScreen>());
        }
      },
    );

    testWidgets(
      'generateRoute handles warm-start path-only and custom-scheme set-password URIs',
      (tester) async {
        for (final routeName in [
          '/student/set-password?id=2021-00123',
          'mindmate://open/student/set-password?id=2021-00123',
        ]) {
          final route =
              RouteGenerator.generateRoute(RouteSettings(name: routeName))
                  as MaterialPageRoute<dynamic>;
          late Widget built;
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) {
                  built = route.builder(context);
                  return const SizedBox.shrink();
                },
              ),
            ),
          );
          expect(built, isA<StudentSetPasswordPage>());
          final page = built as StudentSetPasswordPage;
          expect(page.initialStudentId, '2021-00123');
          expect(page.onPasswordSet, isNotNull);
        }
      },
    );

    testWidgets(
      'generateInitialRoutes and generateRoute handle malformed percent-encoded query params without throwing',
      (tester) async {
        final routes = RouteGenerator.generateInitialRoutes(
          'mindmate://open/student/set-password?id=%FF',
        );
        expect(routes, hasLength(2));
        expect(routes[0].settings.name, RouteNames.login);
        expect(
          routes[1].settings.name,
          'mindmate://open/student/set-password?id=%FF',
        );

        late Widget built;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                built = (routes[1] as MaterialPageRoute).builder(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(built, isA<StudentSetPasswordPage>());
        expect((built as StudentSetPasswordPage).initialStudentId, isNull);
      },
    );
  });

  group('completeMobileStudentPasswordSet', () {
    UserModel student({bool infoRequired = false}) => UserModel(
      id: 'student-uid',
      email: 'student@example.edu',
      schoolId: '2021-00123',
      populationRole: PopulationRole.student,
      mustChangePassword: false,
      personalInfoRequired: infoRequired,
    );

    Future<void> pumpCompletionHarness(
      WidgetTester tester, {
      required _FakeAuthRepository authRepo,
      required _FakeUserRepository userRepo,
      UserModel? priorUser,
    }) async {
      final authProvider = AuthProvider(authRepo);
      final userProvider = UserProvider(userRepo);
      if (priorUser != null) {
        userProvider.setUser(priorUser);
      }

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
            ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ],
          child: MaterialApp(
            initialRoute: '/complete',
            routes: {
              RouteNames.splash: (_) => const _RouteMarker('splash target'),
              RouteNames.login: (_) => const _RouteMarker('login target'),
              RouteNames.studentInformation: (_) =>
                  const _RouteMarker('student info target'),
              '/complete': (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    RouteGenerator.completeMobileStudentPasswordSet(
                      context,
                      '2021-00123',
                      'NewPassword1',
                    );
                  },
                  child: const Text('Complete'),
                ),
              ),
            },
          ),
        ),
      );
    }

    testWidgets(
      'clears prior session first, signs in with Student ID, loads profile, and routes to pending gate',
      (tester) async {
        final events = <String>[];
        final authRepo = _FakeAuthRepository(
          events: events,
          signInUid: 'student-uid',
        );
        final userRepo = _FakeUserRepository(
          events: events,
          user: student(infoRequired: true),
        );

        await pumpCompletionHarness(
          tester,
          authRepo: authRepo,
          userRepo: userRepo,
          priorUser: const UserModel(
            id: 'other-user',
            email: 'other@example.edu',
          ),
        );

        await tester.tap(find.text('Complete'));
        await tester.pumpAndSettle();

        expect(events, [
          'signOut',
          'signInWithStudentId:2021-00123:NewPassword1',
          'fetchUserProfile:student-uid',
        ]);
        expect(find.text('student info target'), findsOneWidget);
      },
    );

    testWidgets('routes to splash when no post-login gate is pending', (
      tester,
    ) async {
      final authRepo = _FakeAuthRepository(
        events: <String>[],
        signInUid: 'student-uid',
      );
      final userRepo = _FakeUserRepository(
        events: <String>[],
        user: student(infoRequired: false),
      );

      await pumpCompletionHarness(
        tester,
        authRepo: authRepo,
        userRepo: userRepo,
      );

      await tester.tap(find.text('Complete'));
      await tester.pumpAndSettle();

      expect(find.text('splash target'), findsOneWidget);
    });

    testWidgets('falls back to login when sign-in fails', (tester) async {
      final authRepo = _FakeAuthRepository(
        events: <String>[],
        signInError: StateError('invalid-credential'),
      );
      final userRepo = _FakeUserRepository(
        events: <String>[],
        user: student(infoRequired: true),
      );

      await pumpCompletionHarness(
        tester,
        authRepo: authRepo,
        userRepo: userRepo,
      );

      await tester.tap(find.text('Complete'));
      await tester.pumpAndSettle();

      expect(find.text('login target'), findsOneWidget);
    });

    testWidgets('falls back to login when profile load fails', (tester) async {
      final authRepo = _FakeAuthRepository(
        events: <String>[],
        signInUid: 'student-uid',
      );
      final userRepo = _FakeUserRepository(
        events: <String>[],
        user: null,
      );

      await pumpCompletionHarness(
        tester,
        authRepo: authRepo,
        userRepo: userRepo,
      );

      await tester.tap(find.text('Complete'));
      await tester.pumpAndSettle();

      expect(find.text('login target'), findsOneWidget);
    });
  });

  group('AppBootstrap deep-link handling', () {
    testWidgets(
      'tolerates slash and custom-scheme cold-start routes during loading and failure states',
      (tester) async {
        for (final initialRoute in [
          '/student/set-password?id=2021-00123',
          'mindmate://open/student/set-password?id=2021-00123',
        ]) {
          tester.binding.platformDispatcher.defaultRouteNameTestValue =
              initialRoute;
          addTearDown(
            tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
          );

          final completer = Completer<void>();
          await tester.pumpWidget(
            AppBootstrap(
              key: ValueKey(initialRoute),
              initializer: () => completer.future,
              child: const MaterialApp(home: _RouteMarker('ready')),
            ),
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Starting MindMate…'), findsOneWidget);

          completer.completeError(StateError('firebase-unavailable'));
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.text('MindMate could not start'), findsOneWidget);
        }
      },
    );

    testWidgets(
      'buffers warm-start deep link arriving during startup and replays it once ready',
      (tester) async {
        final completer = Completer<void>();
        final navKey = GlobalKey<NavigatorState>();

        await tester.pumpWidget(
          AppBootstrap(
            initializer: () => completer.future,
            navigatorKey: navKey,
            child: MaterialApp(
              navigatorKey: navKey,
              initialRoute: '/ready',
              onGenerateRoute: (settings) {
                if (settings.name == RouteNames.splash ||
                    settings.name == '/ready') {
                  return MaterialPageRoute<void>(
                    settings: settings,
                    builder: (_) => const _RouteMarker('ready'),
                  );
                }
                return RouteGenerator.generateRoute(settings);
              },
            ),
          ),
        );
        expect(find.text('Starting MindMate…'), findsOneWidget);

        final handledDuringStartup = await tester.binding.handlePushRoute(
          'mindmate://open/student/set-password?id=2021-00123',
        );
        expect(handledDuringStartup, isTrue);
        expect(find.text('Starting MindMate…'), findsOneWidget);

        completer.complete();
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byType(StudentSetPasswordPage), findsOneWidget);
        expect(find.text('2021-00123'), findsOneWidget);

        // Once ready, subsequent warm-start deep links are handled natively by MaterialApp.
        final handledAfterReady = await tester.binding.handlePushRoute(
          'mindmate://open/student/set-password?id=2024-99999',
        );
        expect(handledAfterReady, isTrue);
        await tester.pumpAndSettle();

        expect(find.text('2024-99999'), findsOneWidget);
      },
    );

    testWidgets(
      'cold-start MindMateApp via AppBootstrap lands on StudentSetPasswordPage with LoginScreen underneath',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(900, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        tester.binding.platformDispatcher.defaultRouteNameTestValue =
            'mindmate://open/student/set-password?id=2021-00123';
        addTearDown(
          tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
        );

        final completer = Completer<void>();
        await tester.pumpWidget(
          AppBootstrap(
            initializer: () => completer.future,
            navigatorKey: MindAidNavigation.navigatorKey,
            child: MultiProvider(
              providers: [
                ChangeNotifierProvider<AuthProvider>(
                  create: (_) => AuthProvider(_FakeAuthRepository(events: [])),
                ),
                ChangeNotifierProvider<UserProvider>(
                  create: (_) => UserProvider(_FakeUserRepository(events: [])),
                ),
                ChangeNotifierProvider<AssessmentProvider>(
                  create: (_) =>
                      AssessmentProvider(_FakeAssessmentRepository()),
                ),
              ],
              child: const MindMateApp(),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Starting MindMate…'), findsOneWidget);

        completer.complete();
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byType(StudentSetPasswordPage), findsOneWidget);
        expect(find.text('2021-00123'), findsOneWidget);
        expect(find.byType(SplashScreen), findsNothing);

        MindAidNavigation.navigatorKey.currentState!.pop();
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      'does not swallow didPushRouteInformation when navigatorKey is null',
      (tester) async {
        final completer = Completer<void>();
        await tester.pumpWidget(
          AppBootstrap(
            initializer: () => completer.future,
            child: const MaterialApp(home: _RouteMarker('web ready')),
          ),
        );

        // With navigatorKey == null, AppBootstrap does not intercept routes;
        // _StartupLoading's MaterialApp handles it safely without throwing.
        final handled = await tester.binding.handlePushRoute(
          '/student/set-password?id=2021-00123',
        );
        expect(handled, isTrue);
        expect(tester.takeException(), isNull);

        completer.complete();
        await tester.pumpAndSettle();
        expect(find.text('web ready'), findsOneWidget);
      },
    );

    testWidgets(
      'ignores root "/" during startup and deduplicates identical cold+warm set-password deep link',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(900, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        tester.binding.platformDispatcher.defaultRouteNameTestValue =
            'mindmate://open/student/set-password?id=2021-00123';
        addTearDown(
          tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
        );

        final completer = Completer<void>();
        await tester.pumpWidget(
          AppBootstrap(
            initializer: () => completer.future,
            navigatorKey: MindAidNavigation.navigatorKey,
            child: MultiProvider(
              providers: [
                ChangeNotifierProvider<AuthProvider>(
                  create: (_) => AuthProvider(_FakeAuthRepository(events: [])),
                ),
                ChangeNotifierProvider<UserProvider>(
                  create: (_) => UserProvider(_FakeUserRepository(events: [])),
                ),
                ChangeNotifierProvider<AssessmentProvider>(
                  create: (_) =>
                      AssessmentProvider(_FakeAssessmentRepository()),
                ),
              ],
              child: const MindMateApp(),
            ),
          ),
        );

        // Duplicate tap of the same deep link during Firebase init should not stack twice.
        await tester.binding.handlePushRoute(
          'mindmate://open/student/set-password?id=2021-00123',
        );
        // A root "/" push during startup must not overwrite or push on top.
        await tester.binding.handlePushRoute('/');
        completer.complete();
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byType(StudentSetPasswordPage), findsOneWidget);
        expect(find.text('2021-00123'), findsOneWidget);

        // Single pop goes straight back to LoginScreen (no duplicate set-password page).
        MindAidNavigation.navigatorKey.currentState!.pop();
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      'ignores root "/" pushed during normal startup without pushing a duplicate route',
      (tester) async {
        final completer = Completer<void>();
        final navKey = GlobalKey<NavigatorState>();
        var rootBuilds = 0;

        await tester.pumpWidget(
          AppBootstrap(
            initializer: () => completer.future,
            navigatorKey: navKey,
            child: MaterialApp(
              navigatorKey: navKey,
              onGenerateRoute: (settings) {
                if (settings.name == RouteNames.splash) {
                  rootBuilds++;
                  return MaterialPageRoute<void>(
                    settings: settings,
                    builder: (_) => const _RouteMarker('root splash'),
                  );
                }
                return RouteGenerator.generateRoute(settings);
              },
            ),
          ),
        );

        await tester.binding.handlePushRoute('/');
        completer.complete();
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text('root splash'), findsOneWidget);
        expect(rootBuilds, 1);
      },
    );

    testWidgets(
      'replaces cold-start set-password page instead of stacking when a different Student ID arrives during startup',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(900, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        tester.binding.platformDispatcher.defaultRouteNameTestValue =
            'mindmate://open/student/set-password?id=2021-00123';
        addTearDown(
          tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
        );

        final completer = Completer<void>();
        await tester.pumpWidget(
          AppBootstrap(
            initializer: () => completer.future,
            navigatorKey: MindAidNavigation.navigatorKey,
            child: MultiProvider(
              providers: [
                ChangeNotifierProvider<AuthProvider>(
                  create: (_) => AuthProvider(_FakeAuthRepository(events: [])),
                ),
                ChangeNotifierProvider<UserProvider>(
                  create: (_) => UserProvider(_FakeUserRepository(events: [])),
                ),
                ChangeNotifierProvider<AssessmentProvider>(
                  create: (_) =>
                      AssessmentProvider(_FakeAssessmentRepository()),
                ),
              ],
              child: const MindMateApp(),
            ),
          ),
        );

        await tester.binding.handlePushRoute(
          'mindmate://open/student/set-password?id=2024-88888',
        );
        completer.complete();
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byType(StudentSetPasswordPage), findsOneWidget);
        expect(find.text('2024-88888'), findsOneWidget);

        // Single pop still returns straight to LoginScreen.
        MindAidNavigation.navigatorKey.currentState!.pop();
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      'warm-start handles malformed percent-encoded query params without crashing',
      (tester) async {
        final completer = Completer<void>();
        final navKey = GlobalKey<NavigatorState>();

        await tester.pumpWidget(
          AppBootstrap(
            initializer: () => completer.future,
            navigatorKey: navKey,
            child: MaterialApp(
              navigatorKey: navKey,
              initialRoute: '/ready',
              onGenerateRoute: (settings) {
                if (settings.name == RouteNames.splash ||
                    settings.name == '/ready') {
                  return MaterialPageRoute<void>(
                    settings: settings,
                    builder: (_) => const _RouteMarker('ready'),
                  );
                }
                return RouteGenerator.generateRoute(settings);
              },
            ),
          ),
        );

        completer.complete();
        await tester.pump();
        await tester.pumpAndSettle();

        final handledInitial = await tester.binding.handlePushRoute(
          'mindmate://open/student/set-password?id=2021-00123',
        );
        expect(handledInitial, isTrue);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Temporary password'),
          'KeepMe123',
        );
        await tester.pump();

        // Invoke AppBootstrap's WidgetsBindingObserver callback directly so
        // Flutter's pre-registered View/MediaQuery observers (whose default
        // didPushRouteInformation calls Uri.queryParametersAll) do not mask
        // AppBootstrap + RouteGenerator's own handling of malformed UTF-8.
        final observer =
            tester.state(find.byType(AppBootstrap)) as WidgetsBindingObserver;

        // Same valid Student ID alongside an unrelated malformed query param
        // must preserve form state without throwing FormatException.
        final handledSameWithBadParam = await observer.didPushRouteInformation(
          RouteInformation(
            uri: Uri.parse(
              'mindmate://open/student/set-password?id=2021-00123&bad=%FF',
            ),
          ),
        );
        expect(handledSameWithBadParam, isTrue);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final tempField = tester.widget<TextFormField>(
          find.widgetWithText(TextFormField, 'Temporary password'),
        );
        expect(tempField.controller?.text, 'KeepMe123');

        // A malformed id=%FF replaces cleanly with an empty Student ID instead of crashing.
        final handledBadId = await observer.didPushRouteInformation(
          RouteInformation(
            uri: Uri.parse('mindmate://open/student/set-password?id=%FF'),
          ),
        );
        expect(handledBadId, isTrue);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(StudentSetPasswordPage), findsOneWidget);
        final idField = tester.widget<TextFormField>(
          find.widgetWithText(TextFormField, 'Student ID'),
        );
        expect(idField.controller?.text, isEmpty);

        // Single pop still returns cleanly to the underlying route.
        navKey.currentState!.pop();
        await tester.pumpAndSettle();
        expect(find.text('ready'), findsOneWidget);
      },
    );
  });

  group('SplashScreen deep-link safety', () {
    testWidgets(
      'does not clobber a deep-linked StudentSetPasswordPage pushed during the splash delay',
      (tester) async {
        final navKey = GlobalKey<NavigatorState>();

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<AuthProvider>(
                create: (_) => AuthProvider(_FakeAuthRepository(events: [])),
              ),
              ChangeNotifierProvider<UserProvider>(
                create: (_) => UserProvider(_FakeUserRepository(events: [])),
              ),
              ChangeNotifierProvider<AssessmentProvider>(
                create: (_) => AssessmentProvider(_FakeAssessmentRepository()),
              ),
            ],
            child: MaterialApp(
              navigatorKey: navKey,
              initialRoute: RouteNames.splash,
              routes: {
                RouteNames.splash: (_) => const SplashScreen(),
                RouteNames.login: (_) => const _RouteMarker('login target'),
              },
              onGenerateRoute: RouteGenerator.generateRoute,
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 400));
        navKey.currentState!.pushNamed('/student/set-password?id=2021-00123');
        await tester.pumpAndSettle();

        expect(find.byType(StudentSetPasswordPage), findsOneWidget);
        expect(find.text('2021-00123'), findsOneWidget);

        // Let the 1.9s splash timer finish underneath.
        await tester.pump(const Duration(milliseconds: 1700));
        await tester.pumpAndSettle();

        // StudentSetPasswordPage stays on top (not clobbered).
        expect(find.byType(StudentSetPasswordPage), findsOneWidget);
        expect(find.text('2021-00123'), findsOneWidget);

        // Navigating back reveals the post-splash route, not a frozen SplashScreen.
        navKey.currentState!.pop();
        await tester.pumpAndSettle();
        expect(find.text('login target'), findsOneWidget);
        expect(find.byType(SplashScreen), findsNothing);
      },
    );

    testWidgets(
      'does not sign out a newly switched student session if SplashScreen profile check fails underneath',
      (tester) async {
        final navKey = GlobalKey<NavigatorState>();
        final events = <String>[];
        final authRepo = _FakeAuthRepository(
          events: events,
          initialActiveUid: 'prior-user',
          signInUid: 'student-b',
        );
        final profileCompleter = Completer<UserModel?>();
        final userRepo = _CompleterUserRepository(
          events: events,
          completer: profileCompleter,
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<AuthProvider>(
                create: (_) => AuthProvider(authRepo),
              ),
              ChangeNotifierProvider<UserProvider>(
                create: (_) => UserProvider(userRepo),
              ),
              ChangeNotifierProvider<AssessmentProvider>(
                create: (_) => AssessmentProvider(_FakeAssessmentRepository()),
              ),
            ],
            child: MaterialApp(
              navigatorKey: navKey,
              initialRoute: RouteNames.splash,
              routes: {
                RouteNames.splash: (_) => const SplashScreen(),
                RouteNames.login: (_) => const _RouteMarker('login target'),
              },
              onGenerateRoute: RouteGenerator.generateRoute,
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 400));
        navKey.currentState!.pushNamed('/student/set-password?id=2021-00123');
        await tester.pumpAndSettle();

        // Let the 1.9s splash delay fire so SplashScreen begins loading prior-user's profile.
        await tester.pump(const Duration(milliseconds: 1700));
        expect(events, contains('fetchUserProfile:prior-user'));

        // Meanwhile, Student B signs in on top while SplashScreen's old fetch is still in flight.
        authRepo._activeUid = 'student-b';

        // Prior-user's profile load now fails with an error.
        profileCompleter.completeError(StateError('stale-session-revoked'));
        await tester.pumpAndSettle();

        // SplashScreen must NOT sign out Student B and must leave StudentSetPasswordPage on top.
        expect(events, isNot(contains('signOut')));
        expect(authRepo.currentUserId, 'student-b');
        expect(find.byType(StudentSetPasswordPage), findsOneWidget);
      },
    );
  });
}

class _CompleterUserRepository extends UserRepository {
  _CompleterUserRepository({required this.events, required this.completer});

  final List<String> events;
  final Completer<UserModel?> completer;

  @override
  Future<UserModel?> fetchUserProfile(String uid) {
    events.add('fetchUserProfile:$uid');
    return completer.future;
  }
}

class _RouteMarker extends StatelessWidget {
  const _RouteMarker(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Scaffold(body: Center(child: Text(label)));
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository({
    required this.events,
    this.signInUid,
    this.signInError,
    String? initialActiveUid,
  }) : _activeUid = initialActiveUid,
       super(AuthService());

  final List<String> events;
  final String? signInUid;
  final Object? signInError;
  String? _activeUid;

  @override
  String? get currentUserId => _activeUid;

  @override
  Future<void> signOut() async {
    events.add('signOut');
    _activeUid = null;
  }

  @override
  Future<UserCredential> signInWithStudentId({
    required String studentId,
    required String password,
  }) async {
    events.add('signInWithStudentId:$studentId:$password');
    if (signInError != null) throw signInError!;
    _activeUid = signInUid;
    return _FakeUserCredential();
  }
}

class _FakeUserCredential implements UserCredential {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeUserRepository extends UserRepository {
  _FakeUserRepository({required this.events, this.user});

  final List<String> events;
  final UserModel? user;

  @override
  Future<UserModel?> fetchUserProfile(String uid) async {
    events.add('fetchUserProfile:$uid');
    return user;
  }
}

class _FakeAssessmentRepository extends AssessmentRepository {
  @override
  Future<bool> ensureQuickAssessmentCompletion(String userId) async => true;
}

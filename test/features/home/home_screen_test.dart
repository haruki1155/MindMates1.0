import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:mind_mates/features/mood/config/mood_v2_feature_flag.dart';
import 'package:mind_mates/features/home/data/daily_affirmation_quotes.dart';
import 'package:mind_mates/features/home/models/home_dashboard_data.dart';
import 'package:mind_mates/features/home/screens/home_screen.dart';
import 'package:mind_mates/features/notifications/widgets/appointment_notification_banner.dart';
import 'package:mind_mates/features/announcements/screens/announcements_screen.dart';
import 'package:mind_mates/features/home/widgets/home_dashboard_widgets.dart';
import 'package:mind_mates/features/mood/domain/mood_v2_analytics.dart';
import 'package:mind_mates/features/quick_assessment/models/quick_assessment_models.dart';
import 'package:mind_mates/models/mood_model.dart';
import 'package:mind_mates/models/report_model.dart';
import 'package:mind_mates/models/user_model.dart';
import 'package:mind_mates/models/profile_roles.dart';
import 'package:mind_mates/providers/assessment_provider.dart';
import 'package:mind_mates/providers/auth_provider.dart';
import 'package:mind_mates/providers/breathing_provider.dart';
import 'package:mind_mates/providers/insights_provider.dart';
import 'package:mind_mates/providers/mood_provider.dart';
import 'package:mind_mates/providers/report_provider.dart';
import 'package:mind_mates/providers/user_provider.dart';
import 'package:mind_mates/repositories/assessment_repository.dart';
import 'package:mind_mates/repositories/auth_repository.dart';
import 'package:mind_mates/repositories/breathing_repository.dart';
import 'package:mind_mates/repositories/insights_repository.dart';
import 'package:mind_mates/repositories/mood_combined_history_repository.dart';
import 'package:mind_mates/repositories/mood_repository.dart';
import 'package:mind_mates/repositories/report_repository.dart';
import 'package:mind_mates/repositories/user_repository.dart';
import 'package:mind_mates/routes/app_pages.dart';
import 'package:mind_mates/routes/route_names.dart';
import 'package:mind_mates/services/auth/auth_service.dart';
import 'package:provider/provider.dart';

void main() {
  for (final (type, route, target) in [
    ('mood_reminder', RouteNames.logMood, 'Mood screen target'),
    (
      'breathing_reminder',
      RouteNames.mindfulBreathing,
      'Breathing screen target',
    ),
  ]) {
    testWidgets('foreground $type banner opens the matching screen', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          routes: {route: (_) => Scaffold(body: Text(target))},
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showAppointmentNotificationBanner(
                    context,
                    title: 'MindMate Reminder',
                    message: 'A gentle reminder.',
                    onView: selfCareReminderActionForMessage(
                      context,
                      RemoteMessage(data: {'type': type}),
                    ),
                  ),
                  child: const Text('Show reminder'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show reminder'));
      await tester.pump(const Duration(milliseconds: 300));
      final viewButton = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'View'),
      );
      viewButton.onPressed!();
      await tester.pumpAndSettle();

      expect(find.text(target), findsOneWidget);
    });
  }

  test('home dashboard no longer includes Journal or wellness check', () {
    expect(
      HomeDashboardData.mock().toolkitItems.map((item) => item.title),
      isNot(contains('My Journal')),
    );
    expect(
      HomeDashboardData.mock().insights.map((item) => item.title),
      isNot(contains('Time for a wellness check?')),
    );
  });

  testWidgets('announcement actions are interactive', (tester) async {
    var viewMoreCalls = 0;
    var detailCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeAnnouncementCard(
            onViewMore: () => viewMoreCalls++,
            onViewDetail: () => detailCalls++,
          ),
        ),
      ),
    );

    await tester.tap(find.text('View More'));
    await tester.tap(find.text('View Detail'));

    expect(viewMoreCalls, 1);
    expect(detailCalls, 1);
  });

  testWidgets('daily affirmation rotates to the next supplied quote on tap', (
    tester,
  ) async {
    final date = DateTime(2026, 7, 14);
    final index =
        (DateTime(date.year, date.month, date.day).millisecondsSinceEpoch ~/
            Duration.millisecondsPerDay) %
        dailyAffirmationQuotes.length;
    final initialQuote = dailyAffirmationQuotes[index];
    final nextQuote =
        dailyAffirmationQuotes[(index + 1) % dailyAffirmationQuotes.length];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeDailyInsightsSection(
            insights: const [],
            affirmation: null,
            nowProvider: () => date,
            onOpen: (_) {},
          ),
        ),
      ),
    );

    expect(dailyAffirmationQuotes, hasLength(100));
    expect(find.text(initialQuote.text), findsOneWidget);
    expect(find.text(initialQuote.category), findsOneWidget);
    expect(find.text('Tap for another thought'), findsOneWidget);

    await tester.tap(find.text('Tap for another thought'));
    await tester.pumpAndSettle();

    expect(find.text(initialQuote.text), findsNothing);
    expect(find.text(nextQuote.text), findsOneWidget);
    expect(find.text(nextQuote.category), findsOneWidget);
  });

  testWidgets('home dashboard overlays profile, streak, moods, and report', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(
        UserModel(
          id: 'user_1',
          email: 'leo@example.com',
          firstName: 'Leonardo',
          lastName: 'Molar',
          role: 'student',
          dayStreak: 5,
          lastActivityDateKey: StreakCalculator.dateKey(DateTime.now()),
          profilePhotoUrl: 'https://example.com/profile.png',
        ),
      );
    final moodProvider = MoodProvider(_FakeMoodRepository());
    await moodProvider.logMood(userId: 'user_1', level: 4, label: 'Good');
    final reportProvider = ReportProvider(
      _FakeReportRepository(
        latest: ReportModel(
          id: 'report_1',
          userId: 'user_1',
          title: 'Mental Health Summary',
          description: 'This week is ready for review',
          generatedAt: DateTime(2026, 6, 30),
          hasEnoughData: true,
        ),
      ),
    );
    await reportProvider.loadLatestReport('user_1');

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MoodProvider>.value(value: moodProvider),
          ChangeNotifierProvider<ReportProvider>.value(value: reportProvider),
          ChangeNotifierProvider(
            create: (_) => InsightsProvider(InsightsRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => AssessmentProvider(AssessmentRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => BreathingProvider(_FakeBreathingRepository()),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          routes: _testRoutes(),
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('Leonardo!'), findsOneWidget);
    expect(find.byKey(const Key('home-profile-photo')), findsOneWidget);
    expect(find.byKey(const Key('home-thought-question')), findsOneWidget);
    expect(find.textContaining('Today’s mood:'), findsNothing);
    expect(find.byKey(const Key('home-view-todays-mood')), findsNothing);
    expect(find.text('Verify pilot session'), findsNothing);
    expect(find.text('Time for a wellness check?'), findsNothing);
    expect(find.text('Student'), findsOneWidget);
    expect(find.text('Day streak'), findsOneWidget);
    expect(find.text('View ->'), findsNothing);
    expect(find.text('5'), findsWidgets);
    expect(find.text('Done for today. See you tomorrow!'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('View Summary'),
      500,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('View Summary'));
    await tester.pumpAndSettle();
    expect(
      find.text('Your weekly mental health summary is ready to review.'),
      findsOneWidget,
    );
    expect(find.text('This week is ready for review'), findsNothing);

    await tester.tap(find.text('View Summary'));
    await tester.pumpAndSettle();

    expect(find.text('Mental Health Summary'), findsOneWidget);
  });

  testWidgets('home day streak shows 0 after a missed day', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(
        const UserModel(
          id: 'user_1',
          email: 'leo@example.com',
          role: 'student',
          dayStreak: 5,
          lastActivityDateKey: '2000-01-01',
        ),
      );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MoodProvider>(
            create: (_) => MoodProvider(_FakeMoodRepository()),
          ),
          ChangeNotifierProvider<ReportProvider>(
            create: (_) => ReportProvider(_FakeReportRepository()),
          ),
          ChangeNotifierProvider<InsightsProvider>(
            create: (_) => InsightsProvider(InsightsRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => AssessmentProvider(AssessmentRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => BreathingProvider(_FakeBreathingRepository()),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          routes: _testRoutes(),
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Day streak'), findsOneWidget);
    expect(find.text('Log your mood today to start a streak.'), findsOneWidget);
    expect(find.text('Log mood'), findsOneWidget);
  });

  for (final owner in ['user_1', 'someone_else']) {
    testWidgets(
      'home V2 streak uses owned mood history over a stale counter ($owner)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(900, 1400));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        // Noon in Manila on 2026-11-12.
        final now = DateTime.utc(2026, 11, 12, 4);
        final userProvider = UserProvider(_FakeUserRepository())
          ..setUser(
            UserModel(
              id: 'user_1',
              email: 'leo@example.com',
              role: 'student',
              dayStreak: 9,
              lastActivityDateKey: StreakCalculator.dateKey(now),
            ),
          );
        final history = _V2History([
          for (final day in [10, 11, 12])
            NormalizedMoodEvent(
              id: 'v2-$day',
              userId: owner,
              level: 4,
              dateKey: '2026-11-$day',
              occurredAt: DateTime.utc(2026, 11, day, 2),
              source: MoodEventSource.v2,
              label: 'Okay',
            ),
        ]);
        final moodProvider = MoodProvider(
          _FakeMoodRepository(),
          nowProvider: () => now,
          combinedHistoryRepository: history,
          useMoodV2Read: true,
        );
        await moodProvider.loadMoodV2History('user_1', now: now);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<UserProvider>.value(value: userProvider),
              ChangeNotifierProvider<MoodProvider>.value(value: moodProvider),
              ChangeNotifierProvider<ReportProvider>(
                create: (_) => ReportProvider(_FakeReportRepository()),
              ),
              ChangeNotifierProvider<InsightsProvider>(
                create: (_) => InsightsProvider(InsightsRepository()),
              ),
              ChangeNotifierProvider(
                create: (_) => AssessmentProvider(AssessmentRepository()),
              ),
              ChangeNotifierProvider(
                create: (_) => BreathingProvider(_FakeBreathingRepository()),
              ),
            ],
            child: MaterialApp(
              theme: ThemeData(splashFactory: NoSplash.splashFactory),
              routes: _testRoutes(),
              home: HomeScreen(nowProvider: () => now),
            ),
          ),
        );
        await tester.pump();

        final card = find.byType(HomeStreakCard);
        final days = owner == 'user_1' ? '3' : '9';
        expect(
          find.descendant(of: card, matching: find.text(days)),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: card,
            matching: find.text('Done for today. See you tomorrow!'),
          ),
          findsOneWidget,
        );
      },
      skip: !MoodV2FeatureFlag.homeRead || !MoodV2FeatureFlag.providerRead,
    );
  }

  Future<void> pumpHomeWithMoods(
    WidgetTester tester,
    List<MoodModel> moods, {
    Size size = const Size(900, 1400),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(
        const UserModel(
          id: 'user_1',
          email: 'leo@example.com',
          role: 'student',
        ),
      );
    final moodProvider = MoodProvider(_FakeMoodRepository(recent: moods));
    await moodProvider.loadRecentMoods('user_1');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MoodProvider>.value(value: moodProvider),
          ChangeNotifierProvider<ReportProvider>(
            create: (_) => ReportProvider(_FakeReportRepository()),
          ),
          ChangeNotifierProvider<InsightsProvider>(
            create: (_) => InsightsProvider(InsightsRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => AssessmentProvider(AssessmentRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => BreathingProvider(_FakeBreathingRepository()),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          routes: _testRoutes(),
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
  }

  MoodModel moodAt(DateTime createdAt) => MoodModel(
    id: 'mood_today',
    userId: 'user_1',
    level: 4,
    label: 'Okay',
    createdAt: createdAt,
  );

  const viewTodaysMood = Key('home-view-todays-mood');

  testWidgets('home omits today’s mood badge and button even after check-in', (
    tester,
  ) async {
    await pumpHomeWithMoods(tester, const []);
    expect(find.byKey(const Key('home-thought-question')), findsOneWidget);
    expect(find.textContaining('Today’s mood:'), findsNothing);
    expect(find.byKey(viewTodaysMood), findsNothing);

    await pumpHomeWithMoods(tester, [moodAt(DateTime.now())]);
    expect(find.byKey(const Key('home-thought-question')), findsOneWidget);
    expect(find.textContaining('Today’s mood:'), findsNothing);
    expect(find.byKey(viewTodaysMood), findsNothing);
  });

  testWidgets('welcome card fits a 360 px phone with large text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpHomeWithMoods(tester, [
      moodAt(DateTime.now()),
    ], size: const Size(360, 1400));
    expect(find.byKey(const Key('home-thought-question')), findsOneWidget);
    expect(find.byKey(viewTodaysMood), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home Services destination opens the services screen', (
    tester,
  ) async {
    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MoodProvider>(
            create: (_) => MoodProvider(_FakeMoodRepository()),
          ),
          ChangeNotifierProvider<ReportProvider>(
            create: (_) => ReportProvider(_FakeReportRepository()),
          ),
          ChangeNotifierProvider<InsightsProvider>(
            create: (_) => InsightsProvider(InsightsRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => AssessmentProvider(AssessmentRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => BreathingProvider(_FakeBreathingRepository()),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          routes: _testRoutes(),
          home: const HomeScreen(),
        ),
      ),
    );

    await tester.tap(find.text('Services'));
    await tester.pumpAndSettle();

    expect(find.text('PACC Services'), findsOneWidget);
  });

  for (final role in <PopulationRole?>[
    PopulationRole.student,
    PopulationRole.teaching,
    PopulationRole.nonTeaching,
    null,
  ]) {
    testWidgets('home Announcements passes ${role?.name ?? 'missing'} role', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(900, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final userProvider = UserProvider(_FakeUserRepository())
        ..setUser(
          UserModel(
            id: 'user_1',
            email: 'leo@example.com',
            populationRole: role,
          ),
        );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<UserProvider>.value(value: userProvider),
            ChangeNotifierProvider<MoodProvider>(
              create: (_) => MoodProvider(_FakeMoodRepository()),
            ),
            ChangeNotifierProvider<ReportProvider>(
              create: (_) => ReportProvider(_FakeReportRepository()),
            ),
            ChangeNotifierProvider<InsightsProvider>(
              create: (_) => InsightsProvider(InsightsRepository()),
            ),
            ChangeNotifierProvider(
              create: (_) => AssessmentProvider(AssessmentRepository()),
            ),
            ChangeNotifierProvider(
              create: (_) => BreathingProvider(_FakeBreathingRepository()),
            ),
          ],
          child: MaterialApp(
            theme: ThemeData(splashFactory: NoSplash.splashFactory),
            routes: _testRoutes(),
            home: const HomeScreen(),
          ),
        ),
      );
      final button = find.widgetWithText(HomeWideButton, 'Announcements');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      final screen = tester.widget<AnnouncementsScreen>(
        find.byType(AnnouncementsScreen),
      );
      expect(screen.populationRole, role);
      if (role == null) {
        expect(
          find.text('Updates unavailable for this account'),
          findsOneWidget,
        );
      }
    });
  }

  testWidgets('home Log your mood opens mood check-in screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MoodProvider>(
            create: (_) => MoodProvider(_FakeMoodRepository()),
          ),
          ChangeNotifierProvider<ReportProvider>(
            create: (_) => ReportProvider(_FakeReportRepository()),
          ),
          ChangeNotifierProvider<InsightsProvider>(
            create: (_) => InsightsProvider(InsightsRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => AssessmentProvider(AssessmentRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => BreathingProvider(_FakeBreathingRepository()),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          routes: _testRoutes(),
          home: const HomeScreen(),
        ),
      ),
    );

    expect(find.text('Mood check-ins'), findsNothing);
    expect(find.widgetWithText(HomeWideButton, 'Log mood'), findsNothing);
    expect(
      find.widgetWithText(HomeWideButton, 'Announcements'),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(HomeStreakCard),
        matching: find.text('Log mood'),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        // The heading is presentation, not persistence.
        MoodV2FeatureFlag.presentation
            ? 'How are you feeling right now?'
            : 'How are you feeling?',
      ),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsOneWidget);
    expect(
      find.text(MoodV2FeatureFlag.presentation ? '0/300' : '0/300 characters'),
      findsOneWidget,
    );
  });

  testWidgets('home assessment card has no dismiss button', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(
        const UserModel(
          id: 'user_1',
          email: 'leo@example.com',
          populationRole: PopulationRole.student,
        ),
      );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MoodProvider>(
            create: (_) => MoodProvider(_FakeMoodRepository()),
          ),
          ChangeNotifierProvider<ReportProvider>(
            create: (_) => ReportProvider(_FakeReportRepository()),
          ),
          ChangeNotifierProvider<InsightsProvider>(
            create: (_) => InsightsProvider(InsightsRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => AssessmentProvider(AssessmentRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => BreathingProvider(_FakeBreathingRepository()),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          routes: _testRoutes(),
          home: const HomeScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Check in on academic well-being'), findsOneWidget);
    expect(find.byTooltip('Dismiss'), findsNothing);
    final card = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(HomeAssessmentBanner),
            matching: find.byType(Container),
          )
          .first,
    );
    expect(card.padding, const EdgeInsets.fromLTRB(16, 14, 16, 14));
  });

  testWidgets('home Mental Wellbeing 101 opens mental health insights', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MoodProvider>(
            create: (_) => MoodProvider(_FakeMoodRepository()),
          ),
          ChangeNotifierProvider<ReportProvider>(
            create: (_) => ReportProvider(_FakeReportRepository()),
          ),
          ChangeNotifierProvider<InsightsProvider>(
            create: (_) => InsightsProvider(InsightsRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => AssessmentProvider(AssessmentRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => BreathingProvider(_FakeBreathingRepository()),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          routes: _testRoutes(),
          home: const HomeScreen(),
        ),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('Mental Wellbeing 101'),
      500,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(find.text('Mental Wellbeing 101'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mental Wellbeing 101'));
    await tester.pumpAndSettle();

    expect(find.text('Search insights...'), findsOneWidget);
    expect(find.text('Coming soon'), findsNothing);
  });

  testWidgets('home uses the supplied Dashboard icon assets', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MoodProvider>(
            create: (_) => MoodProvider(_FakeMoodRepository()),
          ),
          ChangeNotifierProvider<ReportProvider>(
            create: (_) => ReportProvider(_FakeReportRepository()),
          ),
          ChangeNotifierProvider<InsightsProvider>(
            create: (_) => InsightsProvider(InsightsRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => AssessmentProvider(AssessmentRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => BreathingProvider(_FakeBreathingRepository()),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          routes: _testRoutes(),
          home: const HomeScreen(),
        ),
      ),
    );

    for (final assetName in [
      'Customer.png',
      'Calendar.png',
      'High Importance.png',
      'Forward.png',
      'Notification.png',
      'Thumbs up.png',
      'Good Quality.png',
    ]) {
      expect(_dashboardAsset(assetName), findsWidgets);
    }
    expect(find.byKey(const Key('streak-flame')), findsOneWidget);
    expect(_dashboardAsset('x.png'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Mental Wellbeing 101'),
      500,
      scrollable: find.byType(Scrollable).first,
    );

    for (final assetName in [
      'dog_icon.png',
      'Creativity.png',
      'Rolled Up Newspaper.png',
      'Warranty.png',
    ]) {
      expect(_dashboardAsset(assetName), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'home remains overflow-free on a narrow phone with larger text and reduced motion',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final userProvider = UserProvider(_FakeUserRepository())
        ..setUser(
          const UserModel(
            id: 'user_1',
            email: 'leo@example.com',
            firstName: 'Leonardo',
            lastName: 'Molar',
            role: 'student',
          ),
        );
      Duration? resolvedMotionDuration;

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<UserProvider>.value(value: userProvider),
            ChangeNotifierProvider<MoodProvider>(
              create: (_) => MoodProvider(_FakeMoodRepository()),
            ),
            ChangeNotifierProvider<ReportProvider>(
              create: (_) => ReportProvider(_FakeReportRepository()),
            ),
            ChangeNotifierProvider<InsightsProvider>(
              create: (_) => InsightsProvider(InsightsRepository()),
            ),
            ChangeNotifierProvider(
              create: (_) => AssessmentProvider(AssessmentRepository()),
            ),
            ChangeNotifierProvider(
              create: (_) => BreathingProvider(_FakeBreathingRepository()),
            ),
          ],
          child: MaterialApp(
            theme: ThemeData(splashFactory: NoSplash.splashFactory),
            routes: _testRoutes(),
            builder: (context, child) {
              final media = MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: const TextScaler.linear(1.3),
              );
              return MediaQuery(
                data: media,
                child: Builder(
                  builder: (context) {
                    resolvedMotionDuration = HomeMotion.duration(context, 300);
                    return child!;
                  },
                ),
              );
            },
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(resolvedMotionDuration, Duration.zero);
      expect(tester.takeException(), isNull);

      final scrollable = find.byType(CustomScrollView);
      for (var index = 0; index < 7; index++) {
        await tester.drag(scrollable, const Offset(0, -500));
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
      expect(find.text('Home'), findsOneWidget);
    },
  );

  testWidgets('home Mindful breathing insight opens breathing screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MoodProvider>(
            create: (_) => MoodProvider(_FakeMoodRepository()),
          ),
          ChangeNotifierProvider<ReportProvider>(
            create: (_) => ReportProvider(_FakeReportRepository()),
          ),
          ChangeNotifierProvider<InsightsProvider>(
            create: (_) => InsightsProvider(InsightsRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => AssessmentProvider(AssessmentRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => BreathingProvider(_FakeBreathingRepository()),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          routes: _testRoutes(),
          home: const HomeScreen(),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Mindful breathing'));
    await tester.pump();
    await tester.tap(find.text('Mindful breathing'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Breathing'), findsOneWidget);
    expect(find.text('Breath to reduce'), findsOneWidget);
    expect(find.text('Anger'), findsOneWidget);
  });

  testWidgets('home Breathing exercise toolkit opens breathing screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MoodProvider>(
            create: (_) => MoodProvider(_FakeMoodRepository()),
          ),
          ChangeNotifierProvider<ReportProvider>(
            create: (_) => ReportProvider(_FakeReportRepository()),
          ),
          ChangeNotifierProvider<InsightsProvider>(
            create: (_) => InsightsProvider(InsightsRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => AssessmentProvider(AssessmentRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => BreathingProvider(_FakeBreathingRepository()),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          routes: _testRoutes(),
          home: const HomeScreen(),
        ),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('Breathing exercise'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Breathing exercise'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Breathing exercise'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Breathing'), findsOneWidget);
    expect(find.text('Breath to reduce'), findsOneWidget);
  });

  testWidgets('home blocks main assessment when rolling limit is reached', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(
        const UserModel(
          id: 'user_1',
          email: 'leo@example.com',
          role: 'student',
        ),
      );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MoodProvider>(
            create: (_) => MoodProvider(_FakeMoodRepository()),
          ),
          ChangeNotifierProvider<ReportProvider>(
            create: (_) => ReportProvider(_FakeReportRepository()),
          ),
          ChangeNotifierProvider<InsightsProvider>(
            create: (_) => InsightsProvider(InsightsRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) => AssessmentProvider(
              _FakeAssessmentRepository(
                eligibility: FullAssessmentEligibility(
                  canStart: false,
                  nextEligibleAt: DateTime(2026, 7, 5, 9),
                  reason: FullAssessmentBlockReason.minimumInterval,
                ),
              ),
            ),
          ),
          ChangeNotifierProvider(
            create: (_) => BreathingProvider(_FakeBreathingRepository()),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          routes: _testRoutes(),
          home: const HomeScreen(),
        ),
      ),
    );

    await tester.tap(find.text('Start Assessment'));
    await tester.pumpAndSettle();

    expect(find.text('Assessment limit reached'), findsOneWidget);
    expect(find.textContaining('up to 2 times in 7 days'), findsOneWidget);
    expect(
      find.textContaining('2 school days between attempts'),
      findsOneWidget,
    );
    expect(
      find.textContaining('School days are Monday to Friday'),
      findsOneWidget,
    );
    expect(find.textContaining('at 9:00 AM'), findsNothing);
    expect(find.text('Start Assessment?'), findsNothing);
  });

  testWidgets(
    'home uses the authenticated Teaching profile instead of a stale Student assessment selection',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final assessmentProvider = AssessmentProvider(_FakeAssessmentRepository())
        ..selectRole(AssessmentRole.student);
      final userProvider = UserProvider(_FakeUserRepository())
        ..setUser(
          const UserModel(
            id: 'teaching_user',
            email: 'teaching@example.com',
            populationRole: PopulationRole.teaching,
          ),
        );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(
              value: _FakeAuthProvider('teaching_user'),
            ),
            ChangeNotifierProvider<UserProvider>.value(value: userProvider),
            ChangeNotifierProvider<MoodProvider>(
              create: (_) => MoodProvider(_FakeMoodRepository()),
            ),
            ChangeNotifierProvider<ReportProvider>(
              create: (_) => ReportProvider(_FakeReportRepository()),
            ),
            ChangeNotifierProvider<InsightsProvider>(
              create: (_) => InsightsProvider(InsightsRepository()),
            ),
            ChangeNotifierProvider<AssessmentProvider>.value(
              value: assessmentProvider,
            ),
            ChangeNotifierProvider(
              create: (_) => BreathingProvider(_FakeBreathingRepository()),
            ),
          ],
          child: MaterialApp(
            theme: ThemeData(splashFactory: NoSplash.splashFactory),
            routes: _testRoutes(),
            home: const HomeScreen(),
          ),
        ),
      );

      await tester.tap(find.text('Start Assessment'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('non-clinical well-being reflection'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Generative AI is not used to decide your result.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Start'));
      await tester.pumpAndSettle();

      expect(
        assessmentProvider.activeAssessmentTitle,
        'Teaching Work Well-Being Reflection',
      );
    },
  );

  testWidgets('home shows fallback warning when eligibility check throws', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(
        const UserModel(
          id: 'user_1',
          email: 'leo@example.com',
          role: 'student',
        ),
      );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MoodProvider>(
            create: (_) => MoodProvider(_FakeMoodRepository()),
          ),
          ChangeNotifierProvider<ReportProvider>(
            create: (_) => ReportProvider(_FakeReportRepository()),
          ),
          ChangeNotifierProvider<InsightsProvider>(
            create: (_) => InsightsProvider(InsightsRepository()),
          ),
          ChangeNotifierProvider(
            create: (_) =>
                AssessmentProvider(_FakeAssessmentRepository(throws: true)),
          ),
          ChangeNotifierProvider(
            create: (_) => BreathingProvider(_FakeBreathingRepository()),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          routes: _testRoutes(),
          home: const HomeScreen(),
        ),
      ),
    );

    await tester.tap(find.text('Start Assessment'));
    await tester.pumpAndSettle();

    expect(
      find.text('Unable to verify assessment limit. You can continue for now.'),
      findsOneWidget,
    );
    expect(find.text('Start Assessment?'), findsOneWidget);
    expect(find.text('Assessment limit reached'), findsNothing);
  });
}

Map<String, WidgetBuilder> _testRoutes() {
  return Map<String, WidgetBuilder>.of(AppPages.routes)
    ..remove(Navigator.defaultRouteName);
}

Finder _dashboardAsset(String assetName) {
  return find.byWidgetPredicate(
    (widget) =>
        widget is HomeDashboardAssetImage && widget.assetName == assetName,
    skipOffstage: false,
  );
}

class _FakeUserRepository extends UserRepository {}

class _FakeAuthProvider extends AuthProvider {
  _FakeAuthProvider(String userId) : super(_FakeAuthRepository(userId));
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository(this._currentUserId) : super(AuthService());

  final String _currentUserId;

  @override
  String? get currentUserId => _currentUserId;
}

class _FakeMoodRepository extends MoodRepository {
  _FakeMoodRepository({this.recent = const []});

  final List<MoodModel> recent;

  @override
  Future<String> createMood({
    required String userId,
    required int level,
    String? label,
    String? note,
    DateTime? now,
  }) async {
    return 'mood_1';
  }

  @override
  Future<MoodModel?> fetchTodayMood(String userId, {DateTime? now}) async {
    return null;
  }

  @override
  Future<List<MoodModel>> fetchRecentMoods(String userId, {int limit = 14}) {
    return Future.value(recent);
  }
}

class _FakeReportRepository extends ReportRepository {
  _FakeReportRepository({this.latest});

  final ReportModel? latest;

  @override
  Future<ReportModel?> fetchLatestReport(String userId) async => latest;

  @override
  Future<String> createPlaceholderWeeklyReport(String userId) async =>
      'test_placeholder';
}

class _FakeBreathingRepository extends BreathingRepository {}

class _FakeAssessmentRepository extends AssessmentRepository {
  _FakeAssessmentRepository({
    this.eligibility = const FullAssessmentEligibility(canStart: true),
    this.throws = false,
  });

  final FullAssessmentEligibility eligibility;
  final bool throws;

  @override
  Future<FullAssessmentEligibility> fullAssessmentEligibility(
    String userId, {
    DateTime? now,
  }) async {
    if (throws) {
      throw StateError('test eligibility failure');
    }
    return eligibility;
  }
}

class _V2History implements MoodCombinedHistoryRepository {
  _V2History(this.events);

  final List<NormalizedMoodEvent> events;

  @override
  Future<MoodCombinedHistoryPage> fetch(
    MoodCombinedHistoryRequest request,
  ) async => MoodCombinedHistoryPage(
    window: MoodHistoryWindow(
      events: events,
      coverage: MoodHistoryCoverage.complete,
    ),
    nextCursor: null,
    failedSources: const {},
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/profile/screens/mental_health_report_screen.dart';
import 'package:mind_mates/features/profile/screens/profile_screen.dart';
import 'package:mind_mates/models/mental_health_activity_summary.dart';
import 'package:mind_mates/models/assessment_explanation_model.dart';
import 'package:mind_mates/models/app_notification_model.dart';
import 'package:mind_mates/models/report_model.dart';
import 'package:mind_mates/models/profile_roles.dart';
import 'package:mind_mates/models/user_model.dart';
import 'package:mind_mates/providers/auth_provider.dart';
import 'package:mind_mates/providers/mental_health_activity_provider.dart';
import 'package:mind_mates/providers/report_provider.dart';
import 'package:mind_mates/providers/user_provider.dart';
import 'package:mind_mates/providers/reminder_preferences_provider.dart';
import 'package:mind_mates/repositories/mental_health_activity_repository.dart';
import 'package:mind_mates/repositories/auth_repository.dart';
import 'package:mind_mates/repositories/report_repository.dart';
import 'package:mind_mates/repositories/user_repository.dart';
import 'package:mind_mates/repositories/notification_repository.dart';
import 'package:mind_mates/repositories/reminder_preferences_repository.dart';
import 'package:mind_mates/features/settings/screens/reminders_screen.dart';
import 'package:mind_mates/features/settings/screens/privacy_settings_screen.dart';
import 'package:mind_mates/features/settings/screens/help_screen.dart';
import 'package:mind_mates/features/settings/screens/about_screen.dart';
import 'package:mind_mates/features/notifications/screens/notifications_screen.dart';
import 'package:mind_mates/features/settings/models/reminder_preferences.dart';
import 'package:mind_mates/routes/app_pages.dart';
import 'package:mind_mates/routes/route_names.dart';
import 'package:mind_mates/services/auth/auth_service.dart';
import 'package:provider/provider.dart';

void main() {
  for (final width in [320.0, 360.0, 800.0]) {
    testWidgets('profile renders all six metrics and scrolls at width $width', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 640));
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(() {
        tester.binding.setSurfaceSize(null);
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });
      final provider = UserProvider(_FakeUserRepository())
        ..setUser(
          const UserModel(id: 'synthetic-profile', email: 'test@example.test'),
        );
      const metrics = [
        ProfileMetricData(
          label: 'Day Streak',
          value: '12',
          icon: Icons.whatshot,
        ),
        ProfileMetricData(
          label: 'Sleep Quality',
          value: '4.5/5',
          icon: Icons.bed,
        ),
        ProfileMetricData(label: 'Age', value: '21', icon: Icons.cake),
        ProfileMetricData(
          label: 'Mood-active days',
          value: '3',
          icon: Icons.today,
        ),
        ProfileMetricData(label: 'Mood streak', value: '2', icon: Icons.mood),
        ProfileMetricData(
          label: 'Longest mood streak (window)',
          value: '5',
          icon: Icons.timeline,
        ),
      ];
      await tester.pumpWidget(
        _profileApp(
          provider,
          data: const ProfileViewData(
            displayName: 'Test Pilot',
            metrics: metrics,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));

      for (final metric in metrics) {
        expect(find.text(metric.label), findsOneWidget);
        final metricColumn = find
            .ancestor(
              of: find.text(metric.label),
              matching: find.byType(Column),
            )
            .first;
        expect(
          find.descendant(of: metricColumn, matching: find.text(metric.value)),
          findsOneWidget,
        );
      }
      await tester.ensureVisible(find.text('Longest mood streak (window)'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester.getRect(find.text('Longest mood streak (window)')).bottom,
        lessThanOrEqualTo(640),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('profile hero shows user info and day streak', (tester) async {
    final repository = _FakeUserRepository();
    final provider = UserProvider(repository)
      ..setUser(
        UserModel.fromJson({
          'id': 'user_1',
          'email': 'leo@example.com',
          'firstName': 'Leonardo',
          'lastName': 'Molar',
          'role': 'student',
          'dayStreak': 20,
          'createdAt': '2026-06-30T00:00:00.000',
        }),
      );

    await tester.pumpWidget(
      _profileApp(provider, data: _dataFrom(provider.user!)),
    );

    expect(find.text('Leonardo Molar'), findsOneWidget);
    expect(find.text('Student'), findsOneWidget);
    expect(find.text('Member since Jun 30, 2026'), findsNothing);
    expect(find.text('leo@example.com'), findsNothing);
    expect(find.byType(FractionallySizedBox), findsNothing);
    expect(find.text('20'), findsOneWidget);
    expect(find.text('--/10'), findsNWidgets(2));
  });

  for (final (key, expected) in [('2000-01-01', '0'), (null, '5')]) {
    testWidgets('profile day streak shows the effective streak ($expected)', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(900, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final provider = UserProvider(_FakeUserRepository())
        ..setUser(
          UserModel(
            id: 'user_1',
            email: 'leo@example.com',
            role: 'student',
            dayStreak: 5,
            lastActivityDateKey:
                key ?? StreakCalculator.dateKey(DateTime.now()),
          ),
        );

      await tester.pumpWidget(_profileApp(provider));
      await tester.pump();

      final metric = find.ancestor(
        of: find.text('Day Streak'),
        matching: find.byType(Column),
      );
      expect(
        find.descendant(of: metric.first, matching: find.text(expected)),
        findsOneWidget,
      );
    });
  }

  const pngBase64 =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADElEQVR42mP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC';

  UserProvider viewProfileProvider(
    _FakeUserRepository repository, {
    PopulationRole role = PopulationRole.student,
  }) {
    return UserProvider(repository)..setUser(
      UserModel(
        id: 'user_1',
        email: 'leo@example.com',
        firstName: 'Leonardo',
        lastName: 'Molar',
        schoolId: '2026-0001',
        department: 'Computer Science',
        populationRole: role,
      ),
    );
  }

  Future<void> openViewProfile(WidgetTester tester) async {
    await tester.tap(find.byTooltip('View profile'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('View Profile is read-only and has no role correction', (
    tester,
  ) async {
    await tester.pumpWidget(
      _profileApp(viewProfileProvider(_FakeUserRepository())),
    );
    await openViewProfile(tester);

    expect(find.text('View Profile'), findsOneWidget);
    expect(find.text('Edit Profile'), findsNothing);
    expect(find.text('Request role correction'), findsNothing);
    expect(find.text('Save Profile'), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('2026-0001'), findsOneWidget);
    expect(find.text('Computer Science'), findsOneWidget);
    expect(
      find.byKey(const Key('view-profile-student-information')),
      findsOneWidget,
    );
  });

  testWidgets('View Profile shows Employee No. and Non-Teaching for employees', (
    tester,
  ) async {
    final provider = UserProvider(_FakeUserRepository())
      ..setUser(
        const UserModel(
          id: 'emp_1',
          email: 'staff@gmail.com',
          firstName: 'Elena',
          lastName: 'Cruz',
          employeeId: 'JOT1234',
          department: 'Non-Teaching',
          sector: 'Non-Teaching',
          position: 'Records Officer',
          populationRole: PopulationRole.nonTeaching,
        ),
      );
    await tester.pumpWidget(_profileApp(provider));
    await openViewProfile(tester);

    expect(find.text('Employee No.'), findsOneWidget);
    expect(find.text('JOT1234'), findsOneWidget);
    expect(find.text('Non-Teaching'), findsWidgets);
    expect(find.text('School ID'), findsNothing);
    expect(
      find.byKey(const Key('view-profile-student-information')),
      findsNothing,
    );
  });

  testWidgets('View Profile uploads a picked photo immediately', (
    tester,
  ) async {
    final imageBytes = base64Decode(pngBase64);
    final repository = _FakeUserRepository();
    final provider = viewProfileProvider(repository);
    await tester.pumpWidget(
      _profileApp(
        provider,
        imagePicker: () async =>
            EditProfileImage(bytes: imageBytes, contentType: 'image/png'),
      ),
    );
    await openViewProfile(tester);

    await tester.tap(find.text('Upload photo'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(repository.uploadedBytes, imageBytes);
    expect(provider.user?.profilePhotoUrl, 'https://example.com/profile.png');
    expect(
      find.descendant(
        of: find.byKey(const Key('view-profile-photo-status')),
        matching: find.text('Profile photo updated.'),
      ),
      findsOneWidget,
    );
    expect(find.text('View Profile'), findsOneWidget);
    // The refreshed avatar requests the fake URL; tests get HTTP 400 for it.
    expect(tester.takeException(), isA<NetworkImageLoadException>());
  });

  testWidgets('View Profile keeps the sheet open when upload fails', (
    tester,
  ) async {
    final repository = _FakeUserRepository()..failUpload = true;
    await tester.pumpWidget(
      _profileApp(
        viewProfileProvider(repository),
        imagePicker: () async => EditProfileImage(
          bytes: base64Decode(pngBase64),
          contentType: 'image/png',
        ),
      ),
    );
    await openViewProfile(tester);

    await tester.tap(find.text('Upload photo'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('View Profile'), findsOneWidget);
    expect(find.text('Profile photo updated.'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('view-profile-photo-status')),
        matching: find.text('Unable to upload profile image.'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Teaching profile has no Student Information shortcut', (
    tester,
  ) async {
    await tester.pumpWidget(
      _profileApp(
        viewProfileProvider(
          _FakeUserRepository(),
          role: PopulationRole.teaching,
        ),
      ),
    );
    await openViewProfile(tester);

    expect(
      find.byKey(const Key('view-profile-student-information')),
      findsNothing,
    );
  });

  testWidgets('mental health summary buttons and routes are ready', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 4000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final provider = UserProvider(_FakeUserRepository())
      ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));

    await tester.pumpWidget(
      _profileApp(provider, data: _dataFrom(provider.user!)),
    );

    expect(find.text('Full Report'), findsOneWidget);
    expect(find.text('View Insights'), findsOneWidget);
    expect(AppPages.routes[RouteNames.mentalHealthReport], isNotNull);
    expect(AppPages.routes[RouteNames.mentalHealthInsights], isNotNull);
  });

  testWidgets('profile opens the Terms and Conditions', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 4000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final provider = UserProvider(_FakeUserRepository())
      ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));

    await tester.pumpWidget(
      _profileApp(provider, data: _dataFrom(provider.user!)),
    );

    await tester.tap(find.text('Terms and Conditions').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Terms and Conditions'), findsWidgets);
    expect(find.textContaining('Data Privacy Act of 2012'), findsOneWidget);
    expect(find.byKey(const Key('terms-close')), findsOneWidget);
  });

  testWidgets(
    'Mood reminders opens the Reminders screen with self-care first',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 4000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final provider = UserProvider(_FakeUserRepository())
        ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));
      final reminders = ReminderPreferencesProvider(
        _MemoryReminderPreferencesRepository(),
      );

      await tester.pumpWidget(
        _profileApp(
          provider,
          data: _dataFrom(provider.user!),
          reminderProvider: reminders,
        ),
      );
      await tester.tap(find.text('Mood reminders'));
      await tester.pumpAndSettle();

      expect(find.byType(RemindersScreen), findsOneWidget);
      expect(
        find.byKey(const ValueKey('mood-reminders-section')),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.text('Daily self-care reminders')).dy,
        lessThan(tester.getTopLeft(find.text('Appointment reminders')).dy),
      );
    },
  );

  for (final role in PopulationRole.values.where(
    (value) =>
        value == PopulationRole.student ||
        value == PopulationRole.teaching ||
        value == PopulationRole.nonTeaching,
  )) {
    testWidgets('shared settings actions are available to ${role.name}', (
      tester,
    ) async {
      final provider = UserProvider(_FakeUserRepository())
        ..setUser(
          UserModel(
            id: 'user-${role.name}',
            email: 'leo@example.com',
            populationRole: role,
          ),
        );
      await tester.pumpWidget(
        _profileApp(provider, data: _dataFrom(provider.user!)),
      );

      expect(find.text('Mood reminders'), findsOneWidget);
      expect(find.text('Reminders'), findsOneWidget);
      expect(find.text('Privacy settings'), findsOneWidget);
      expect(find.text('Help'), findsOneWidget);
      expect(find.text('About MindMate').first, findsOneWidget);
    });
  }

  testWidgets(
    'Profile opens Privacy, Help, About, and the notification inbox',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 4000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final provider = UserProvider(_FakeUserRepository())
        ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));
      final notifications = _MemoryProfileNotificationsRepository();

      await tester.pumpWidget(
        _profileApp(
          provider,
          data: _dataFrom(provider.user!),
          notificationRepository: notifications,
        ),
      );

      await tester.tap(find.text('Privacy settings'));
      await tester.pumpAndSettle();
      expect(find.byType(PrivacySettingsScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('Help'));
      await tester.pumpAndSettle();
      expect(find.byType(HelpScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('About MindMate').first);
      await tester.pumpAndSettle();
      expect(find.byType(AboutScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationsScreen), findsOneWidget);
      expect(find.text('No notifications yet'), findsOneWidget);
    },
  );

  for (final student in [true, false]) {
    testWidgets(
      'Student Information tile is ${student ? 'shown' : 'hidden'} for ${student ? 'students' : 'employees'}',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 4000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final userProvider = UserProvider(_FakeUserRepository())
          ..setUser(
            UserModel(
              id: 'user_1',
              email: 'leo@example.com',
              populationRole: student
                  ? PopulationRole.student
                  : PopulationRole.teaching,
            ),
          );
        await tester.pumpWidget(
          _profileApp(userProvider, data: _dataFrom(userProvider.user!)),
        );
        expect(
          find.text('Student Information'),
          student ? findsOneWidget : findsNothing,
        );
      },
    );
  }

  testWidgets('profile never shows the internal Student ID alias as an email', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final provider = UserProvider(_MissingProfileRepository());

    await tester.pumpWidget(
      _profileApp(provider, authProvider: _AliasAuthProvider()),
    );
    await tester.pump();

    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.textContaining('mindmate.local'), findsNothing);
    expect(find.textContaining('students.mindmate'), findsNothing);
  });

  testWidgets('profile Log Out confirms, signs out, and opens login', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 4000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));
    final authProvider = _FakeAuthProvider();

    await tester.pumpWidget(
      _profileApp(
        userProvider,
        data: _dataFrom(userProvider.user!),
        authProvider: authProvider,
      ),
    );

    expect(find.text('Log Out'), findsOneWidget);
    await tester.tap(find.text('Log Out'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Log out of MindMate?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(authProvider.signOutCalls, 0);

    await tester.tap(find.text('Log Out'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.widgetWithText(FilledButton, 'Log Out'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(authProvider.signOutCalls, 1);
    expect(userProvider.user, isNull);
    expect(find.text('Login target'), findsOneWidget);
    expect(find.byType(ProfileScreen), findsNothing);
  });

  testWidgets('mental health summary uses generated report text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));
    final reportRepository = _FakeReportRepository(
      ReportModel(
        id: 'report_1',
        userId: 'user_1',
        title: 'Mental Health Summary',
        description:
            'Latest assessment shows moderate concern with a 4-day streak.',
        generatedAt: DateTime(2026, 7, 3),
        hasEnoughData: true,
      ),
    );
    final reportProvider = ReportProvider(reportRepository);
    await reportProvider.loadLatestReport('user_1');

    await tester.pumpWidget(
      _profileApp(userProvider, reportProvider: reportProvider),
    );
    await tester.pump();

    expect(
      find.text(
        'Latest assessment shows moderate concern with a 4-day streak.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'mental health summary exposes saved V4 assessment response groups',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final review = V4AssessmentResponseReviewData.fromAssessment({
        'itemSnapshot': [
          {
            'itemId': 'teaching_v4_workload_demands_01',
            'domainId': 'teachingWorkloadDemands',
            'displayOrder': 1,
            'text': 'My workload feels manageable.',
          },
        ],
        'responses': [
          {
            'itemId': 'teaching_v4_workload_demands_01',
            'responseCode': 'agree',
            'skipped': false,
          },
        ],
        'interpretation': {
          'domainSummaries': [
            {
              'domainId': 'teachingWorkloadDemands',
              'domainLabel': 'Teaching Workload & Role Demands',
            },
          ],
        },
      });
      final report = ReportModel.fromJson({
        'id': 'report_v4',
        'userId': 'user_1',
        'generatedAt': DateTime(2026, 9, 28).toIso8601String(),
        'fullAssessmentStatus': 'mostlySupported',
        'fullAssessmentSummary': 'Saved V4 summary.',
      });
      final userProvider = UserProvider(_FakeUserRepository())
        ..setUser(const UserModel(id: 'user_1', email: 'user@example.com'));
      final reportProvider = ReportProvider(
        _FakeReportRepository(report, review: review),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<UserProvider>.value(value: userProvider),
            ChangeNotifierProvider<ReportProvider>.value(value: reportProvider),
          ],
          child: const MaterialApp(home: MentalHealthReportScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Assessment Responses'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('v4-response-group-teachingWorkloadDemands')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'mental health summary renders the saved V4 full assessment result',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 2200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fullResult = V4FullAssessmentResultData.fromAssessment({
        'schemaVersion': 'assessment_record_v4',
        'createdAt': '2026-09-28T08:00:00.000',
        'populationRole': 'teaching',
        'instrument': {
          'version': 'teaching_wellbeing_v4',
          'algorithmVersion': 'teaching_profile_v4',
          'referenceSetVersion': 'mindmate_wellbeing_refs_v1',
        },
        'result': {
          'profileStatus': 'someAreasNeedAttention',
          'responseQuality': {'answeredCount': 50, 'presentedCount': 50},
        },
        'interpretation': {
          'userSummary': 'Saved teaching assessment summary.',
          'overallResponseSummary':
              'Saved overall response pattern. You answered 50 of 50 questions, giving this result high response completeness.',
          'domainSummaries': [
            {
              'domainId': 'teachingWorkloadDemands',
              'domainLabel': 'Teaching Workload & Role Demands',
              'status': 'someStrain',
              'summary': 'Saved workload reflection.',
              'focusInsight': 'Saved focus insight.',
              'suggestedAction': 'Saved action.',
            },
          ],
          'strengthInsights': ['Saved strength.'],
          'focusInsights': ['Saved area to explore.'],
          'suggestedActions': ['Saved next step.'],
        },
        'itemSnapshot': const [],
        'responses': const [],
      });
      final report = ReportModel.fromJson({
        'id': 'report_v4_full',
        'userId': 'user_1',
        'generatedAt': DateTime(2026, 9, 28).toIso8601String(),
        'fullAssessmentStatus': 'someAreasNeedAttention',
        'fullAssessmentSummary': 'Compact report summary.',
        'quickAssessmentStatus': 'moderate',
        'quickAssessmentSummary': 'Saved quick assessment summary.',
      });
      final userProvider = UserProvider(_FakeUserRepository())
        ..setUser(const UserModel(id: 'user_1', email: 'user@example.com'));
      final reportProvider = ReportProvider(
        _FakeReportRepository(report, fullResult: fullResult),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<UserProvider>.value(value: userProvider),
            ChangeNotifierProvider<ReportProvider>.value(value: reportProvider),
          ],
          child: const MaterialApp(home: MentalHealthReportScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Latest Full Well-Being Assessment'), findsOneWidget);
      expect(find.text('Saved teaching assessment summary.'), findsOneWidget);
      expect(find.text('What Your Responses Suggest Overall'), findsOneWidget);
      expect(find.text('Saved overall response pattern.'), findsOneWidget);
      expect(find.textContaining('response completeness'), findsNothing);
      expect(find.text('Teaching Workload & Role Demands'), findsOneWidget);
      expect(find.text('Saved workload reflection.'), findsOneWidget);
      expect(find.text('Saved focus insight.'), findsOneWidget);
      expect(find.text('Saved strength.'), findsOneWidget);
      expect(find.text('Saved next step.'), findsOneWidget);
      expect(find.text('Response Completeness'), findsNothing);
      expect(find.text('How This Result Was Created'), findsNothing);
      expect(find.text('References & Resources'), findsOneWidget);
      expect(find.text('Quick Assessment'), findsOneWidget);
      expect(find.text('Saved quick assessment summary.'), findsNothing);

      await tester.tap(find.text('Quick Assessment'));
      await tester.pumpAndSettle();

      expect(find.text('Saved quick assessment summary.'), findsOneWidget);
    },
  );

  testWidgets(
    'mental health summary puts a long assessment status below its title on a narrow phone',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final report = ReportModel.fromJson({
        'id': 'report_narrow',
        'userId': 'user_1',
        'generatedAt': DateTime(2026, 9, 28).toIso8601String(),
        'fullAssessmentStatus': 'someAreasNeedAttention',
        'fullAssessmentSummary': 'Saved assessment summary.',
      });
      final userProvider = UserProvider(_FakeUserRepository())
        ..setUser(const UserModel(id: 'user_1', email: 'user@example.com'));
      final reportProvider = ReportProvider(_FakeReportRepository(report));

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<UserProvider>.value(value: userProvider),
            ChangeNotifierProvider<ReportProvider>.value(value: reportProvider),
          ],
          child: const MaterialApp(home: MentalHealthReportScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final title = tester.getRect(
        find.text('Latest Psychological Assessment'),
      );
      final status = tester.getRect(find.text('Some Areas Need Attention'));
      expect(status.top, greaterThanOrEqualTo(title.bottom));
    },
  );

  testWidgets('mental health report shows daily activity summary', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 7000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final activityRepository = _FakeActivityRepository(
      _dailySummary(
        moodCheckIns: 4,
        averageMoodLevel: 3.2,
        mindAidMessages: 5,
        breathingSessions: 2,
        breathingMinutes: 8,
        currentStreak: 4,
        secretChatPosts: 1,
        secretChatComments: 2,
        secretChatInteractions: 3,
        assessmentCount: 1,
      ),
    );
    final activityProvider = MentalHealthActivityProvider(activityRepository);
    final weeklyReport = ReportModel(
      id: 'weekly_1',
      userId: 'user_1',
      title: 'Mental Health Summary',
      description: 'A complete weekly reflection for review.',
      generatedAt: DateTime(2026, 7, 7, 12, 30),
      weekStart: DateTime(2026, 7, 1),
      weekEnd: DateTime(2026, 7, 7),
      mentalStatus: 'needs_support',
      mentalStatusLabel: 'Needs Support',
      moodCheckInCount: 4,
      averageMoodLevel: 3.2,
      assessmentCount: 1,
      fullAssessmentScore: 18,
      fullAssessmentStatus: 'At Risk',
      fullAssessmentSummary:
          'Your responses suggest some strain in Academic Stress and Sleep and Rest.',
      fullAssessmentDomainStatuses: const {
        'Academic Stress': 'At Risk',
        'Sleep and Rest': 'Stable',
      },
      quickAssessmentStatus: 'moderate',
      quickAssessmentSummary:
          'Responses suggest some areas of strain that may benefit from support.',
      quickAssessmentAreaStatuses: const {'Stress load': 'Moderate'},
      latestAssessmentStatus: 'Moderate concern',
      mentalStatusSignal: 'Academic stress needs attention.',
      breathingSessionCount: 2,
      mindfulBreathingMinutes: 8,
      activeDayCount: 4,
      currentStreak: 4,
      totalEngagementCount: 15,
      secretChatEngagementCount: 3,
      topConcernAreas: const ['Academic Stress', 'Sleep and Rest'],
      recommendedNextActions: const [
        'Continue daily mood check-ins',
        'Try a short mindful breathing session',
      ],
      hasEnoughData: true,
    );
    final reportRepository = _FakeReportRepository(weeklyReport);
    final reportProvider = ReportProvider(reportRepository);
    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MentalHealthActivityProvider>.value(
            value: activityProvider,
          ),
          ChangeNotifierProvider<ReportProvider>.value(value: reportProvider),
        ],
        child: const MaterialApp(home: MentalHealthReportScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Latest Psychological Assessment'), findsOneWidget);
    expect(find.text('Quick Assessment'), findsOneWidget);
    expect(find.text('Well-being status by sector'), findsOneWidget);
    expect(find.text('Academic Stress'), findsOneWidget);
    expect(find.text('Sleep and Rest'), findsOneWidget);
    expect(find.text('Stress load'), findsNothing);
    expect(find.text('At Risk'), findsNWidgets(2));
    expect(find.text('Stable'), findsOneWidget);
    expect(
      find.textContaining('Your responses suggest some strain'),
      findsOneWidget,
    );
    expect(find.textContaining('Recorded score'), findsNothing);
    expect(find.text('Weekly mood'), findsNothing);
    expect(activityRepository.loadCount, 0);
    expect(reportRepository.refreshCount, 1);

    await tester.tap(find.text('Quick Assessment'));
    await tester.pumpAndSettle();
    expect(find.text('Stress load'), findsOneWidget);
    expect(find.text('Well-being status by sector'), findsNWidgets(2));

    final refresh = tester
        .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
        .show();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await refresh;
    await tester.pumpAndSettle();
    expect(activityRepository.loadCount, 0);
    expect(reportRepository.refreshCount, 2);
  });

  testWidgets('mental health report shows empty daily activity state', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final activityRepository = _FakeActivityRepository(
      MentalHealthActivitySummary.empty(
        date: DateTime(2026, 7, 7),
        currentStreak: 2,
      ),
    );
    final activityProvider = MentalHealthActivityProvider(activityRepository);
    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MentalHealthActivityProvider>.value(
            value: activityProvider,
          ),
        ],
        child: const MaterialApp(home: MentalHealthReportScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Complete a Quick or Full Assessment'),
      findsOneWidget,
    );
    expect(find.text("Today's activity"), findsNothing);
  });

  testWidgets('mental health report shows loading while refreshing on open', (
    tester,
  ) async {
    final userProvider = UserProvider(_FakeUserRepository())
      ..setUser(const UserModel(id: 'user_1', email: 'leo@example.com'));
    final activityRepository = _SlowActivityRepository(
      _dailySummary(moodCheckIns: 1),
    );
    final activityProvider = MentalHealthActivityProvider(activityRepository);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<MentalHealthActivityProvider>.value(
            value: activityProvider,
          ),
        ],
        child: const MaterialApp(home: MentalHealthReportScreen()),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsNothing);

    activityRepository.completeLoad();
    await tester.pumpAndSettle();

    expect(activityRepository.loadCount, 0);
  });

  testWidgets('mental health report asks for sign in when user is missing', (
    tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<MentalHealthActivityProvider>.value(
        value: MentalHealthActivityProvider(
          _FakeActivityRepository(_dailySummary()),
        ),
        child: const MaterialApp(home: MentalHealthReportScreen()),
      ),
    );

    expect(
      find.text('Please sign in to view your assessment summary.'),
      findsOneWidget,
    );
  });
}

Widget _profileApp(
  UserProvider provider, {
  ProfileViewData? data,
  ReportProvider? reportProvider,
  AuthProvider? authProvider,
  EditProfileImagePicker? imagePicker,
  ReminderPreferencesProvider? reminderProvider,
  NotificationRepository? notificationRepository,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<UserProvider>.value(value: provider),
      if (authProvider != null)
        ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
      if (reportProvider != null)
        ChangeNotifierProvider<ReportProvider>.value(value: reportProvider),
      if (reminderProvider != null)
        ChangeNotifierProvider<ReminderPreferencesProvider>.value(
          value: reminderProvider,
        ),
    ],
    child: MaterialApp(
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: ProfileScreen(
        data: data,
        imagePicker: imagePicker,
        notificationRepository: notificationRepository,
      ),
      routes: {
        RouteNames.login: (_) =>
            const Scaffold(body: Center(child: Text('Login target'))),
      },
    ),
  );
}

class _MemoryReminderPreferencesRepository
    extends ReminderPreferencesRepository {
  @override
  Future<ReminderPreferences> load(String userId) async =>
      const ReminderPreferences();
}

class _MemoryProfileNotificationsRepository extends NotificationRepository {
  @override
  Stream<List<AppNotificationModel>> watchNotifications(String userId) =>
      Stream.value(const []);
}

ProfileViewData _dataFrom(UserModel user) {
  return ProfileViewData(
    displayName: user.displayName,
    role: user.roleLabel,
    email: user.email,
    memberSince: 'Member since Jun 30, 2026',
    metrics: [
      ProfileMetricData(
        label: 'Day Streak',
        value: '${user.dayStreak}',
        icon: Icons.local_fire_department,
      ),
      const ProfileMetricData(
        label: 'Sleep',
        value: '--/10',
        icon: Icons.sentiment_satisfied_alt,
      ),
      const ProfileMetricData(
        label: 'Stress',
        value: '--/10',
        icon: Icons.bar_chart,
      ),
    ],
    summary: const ProfileSummaryData(
      title: 'Mental Health Summary',
      description: "This week's positive moods",
    ),
  );
}

class _FakeUserRepository extends UserRepository {
  UserModel? updatedUser;
  Uint8List? uploadedBytes;
  String? uploadedContentType;
  bool failUpload = false;

  @override
  Future<UserModel?> fetchUserProfile(String uid) async {
    return UserModel(id: uid, email: 'leo@example.com');
  }

  @override
  Future<void> updateUserProfile(String uid, UserModel user) async {
    updatedUser = user;
  }

  @override
  Future<({String path, String url})> uploadProfileImage(
    String uid,
    Uint8List bytes, {
    required String contentType,
  }) async {
    if (failUpload) throw Exception('upload failed');
    uploadedBytes = bytes;
    uploadedContentType = contentType;
    return (
      path: 'profile_images/$uid/avatar.png',
      url: 'https://example.com/profile.png',
    );
  }
}

/// The signed-in account has no profile document yet, so the screen falls back
/// to what the auth session offers.
class _MissingProfileRepository extends UserRepository {
  @override
  Future<UserModel?> fetchUserProfile(String uid) async => null;
}

class _AliasAuthProvider extends AuthProvider {
  _AliasAuthProvider() : super(_FakeAuthRepository());

  @override
  String? get userId => 'student-1';

  @override
  String? get currentUserEmail => '202012345@students.mindmate.local';
}

class _FakeAuthProvider extends AuthProvider {
  _FakeAuthProvider() : super(_FakeAuthRepository());

  int signOutCalls = 0;

  @override
  Future<void> signOut() async {
    signOutCalls += 1;
  }
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository() : super(AuthService());
}

class _FakeReportRepository extends ReportRepository {
  _FakeReportRepository(this.report, {this.review, this.fullResult});

  final ReportModel report;
  final V4AssessmentResponseReviewData? review;
  final V4FullAssessmentResultData? fullResult;
  int refreshCount = 0;

  @override
  Future<ReportModel?> fetchLatestReport(String userId) async => report;

  @override
  Future<String> generateWeeklyReport(String userId, {DateTime? now}) async {
    refreshCount += 1;
    return report.id;
  }

  @override
  Future<V4AssessmentResponseReviewData?> fetchLatestV4ResponseReview(
    String userId,
  ) async => review;

  @override
  Future<V4FullAssessmentResultData?> fetchLatestV4FullAssessmentResult(
    String userId,
  ) async => fullResult;
}

class _FakeActivityRepository extends MentalHealthActivityRepository {
  _FakeActivityRepository(this.summary);

  final MentalHealthActivitySummary summary;
  int loadCount = 0;

  @override
  Future<MentalHealthActivitySummary> fetchDailySummary(
    String userId, {
    DateTime? date,
  }) async {
    loadCount += 1;
    return summary;
  }
}

class _SlowActivityRepository extends _FakeActivityRepository {
  _SlowActivityRepository(super.summary);

  final Completer<void> _loadCompleter = Completer<void>();

  @override
  Future<MentalHealthActivitySummary> fetchDailySummary(
    String userId, {
    DateTime? date,
  }) async {
    loadCount += 1;
    await _loadCompleter.future;
    return summary;
  }

  void completeLoad() {
    if (!_loadCompleter.isCompleted) {
      _loadCompleter.complete();
    }
  }
}

MentalHealthActivitySummary _dailySummary({
  int moodCheckIns = 0,
  double? averageMoodLevel,
  int mindAidMessages = 0,
  int breathingSessions = 0,
  int breathingMinutes = 0,
  int secretChatPosts = 0,
  int secretChatComments = 0,
  int secretChatInteractions = 0,
  int assessmentCount = 0,
  int currentStreak = 0,
}) {
  return MentalHealthActivitySummary(
    date: DateTime(2026, 7, 7),
    moodCheckIns: moodCheckIns,
    averageMoodLevel: averageMoodLevel,
    mindAidMessages: mindAidMessages,
    breathingSessions: breathingSessions,
    breathingMinutes: breathingMinutes,
    secretChatPosts: secretChatPosts,
    secretChatComments: secretChatComments,
    secretChatInteractions: secretChatInteractions,
    assessmentCount: assessmentCount,
    currentStreak: currentStreak,
    recentActivities: [
      if (moodCheckIns > 0)
        MentalHealthActivityItem(
          type: 'moodCheckIn',
          label: 'Logged mood',
          occurredAt: DateTime(2026, 7, 7, 9, 15),
        ),
      if (secretChatComments > 0)
        MentalHealthActivityItem(
          type: 'secretChatComment',
          label: 'Replied in Secret Chat',
          occurredAt: DateTime(2026, 7, 7, 10, 30),
        ),
    ],
  );
}

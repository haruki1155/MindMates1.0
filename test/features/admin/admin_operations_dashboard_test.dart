import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/admin/screens/admin_operations_dashboard.dart';
import 'package:mind_mates/features/admin/screens/admin_portal.dart';
import 'package:mind_mates/features/admin/theme/admin_theme.dart';
import 'package:mind_mates/models/admin_inquiry_model.dart';
import 'package:mind_mates/models/appointment_model.dart';
import 'package:mind_mates/models/profile_roles.dart';
import 'package:mind_mates/models/user_model.dart';
import 'package:mind_mates/repositories/admin_portal_repository.dart';

class _FakeDashboardRepository extends AdminPortalRepository {
  _FakeDashboardRepository({
    required this.users,
    required this.inquiries,
    required this.assessments,
    required this.appointments,
  });

  final Stream<List<UserModel>> users;
  final Stream<List<AdminInquiryModel>> inquiries;
  final Stream<List<AdminAssessmentRecord>> assessments;
  final Stream<List<AppointmentModel>> appointments;

  int watchUsersCalls = 0;
  int watchInquiriesCalls = 0;
  int watchAssessmentsCalls = 0;
  int watchAppointmentsCalls = 0;

  @override
  AccessRole get currentAccessRole => AccessRole.admin;

  @override
  bool get isSuperAdmin => true;

  @override
  User? get currentAuthUser => null;

  @override
  String? get currentUserId => 'admin-1';

  @override
  Stream<List<UserModel>> watchUsers() {
    watchUsersCalls++;
    return users;
  }

  @override
  Stream<List<AdminInquiryModel>> watchInquiries() {
    watchInquiriesCalls++;
    return inquiries;
  }

  @override
  Stream<List<AdminAssessmentRecord>> watchAssessments() {
    watchAssessmentsCalls++;
    return assessments;
  }

  @override
  Stream<List<AppointmentModel>> watchAppointments() {
    watchAppointmentsCalls++;
    return appointments;
  }
}

void main() {
  final fixedNow = DateTime.utc(2026, 11, 21, 6, 0);

  testWidgets(
    'shows loading state without artificial zeros while streams wait',
    (tester) async {
      final usersCtrl = StreamController<List<UserModel>>();
      final inquiriesCtrl = StreamController<List<AdminInquiryModel>>();
      final assessmentsCtrl = StreamController<List<AdminAssessmentRecord>>();
      final appointmentsCtrl = StreamController<List<AppointmentModel>>();
      addTearDown(() async {
        await usersCtrl.close();
        await inquiriesCtrl.close();
        await assessmentsCtrl.close();
        await appointmentsCtrl.close();
      });

      final repo = _FakeDashboardRepository(
        users: usersCtrl.stream,
        inquiries: inquiriesCtrl.stream,
        assessments: assessmentsCtrl.stream,
        appointments: appointmentsCtrl.stream,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AdminTheme.data,
          home: Scaffold(
            body: AdminOperationsDashboardPage(
              repository: repo,
              onNavigate: (_) {},
              clock: () => fixedNow,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Loading live operations overview…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Active users (last 30 days)'), findsNothing);
    },
  );

  testWidgets('shows access panel on permission-denied stream error', (
    tester,
  ) async {
    final repo = _FakeDashboardRepository(
      users: Stream.error(StateError('permission-denied')),
      inquiries: Stream.value(const []),
      assessments: Stream.value(const []),
      appointments: Stream.value(const []),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AdminTheme.data,
        home: Scaffold(
          body: AdminOperationsDashboardPage(
            repository: repo,
            onNavigate: (_) {},
            clock: () => fixedNow,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('requires an authenticated staff account'),
      findsOneWidget,
    );
  });

  testWidgets(
    'renders honest analytics, interactive charts, and responsive widths',
    (tester) async {
      final navigated = <AdminPortalPage>[];
      final repo = _FakeDashboardRepository(
        users: Stream.value([
          UserModel(
            id: 'u1',
            email: 'u1@example.com',
            name: 'Student One',
            firstName: 'Student',
            lastName: 'One',
            role: 'student',
            accessRole: AccessRole.appUser,
            lastActiveAt: fixedNow.subtract(const Duration(hours: 2)),
          ),
        ]),
        inquiries: Stream.value([
          AdminInquiryModel(
            id: 'i1',
            userId: 'u1',
            name: 'Student One',
            email: 'u1@example.com',
            category: 'General',
            subject: 'Help',
            message: 'Need help',
            status: InquiryStatus.pending,
            createdAt: fixedNow.subtract(const Duration(hours: 30)),
          ),
        ]),
        assessments: Stream.value([
          AdminAssessmentRecord(
            id: 'as1',
            userId: 'u1',
            type: 'full',
            createdAt: fixedNow.subtract(const Duration(days: 1)),
            status: 'generally_supported',
          ),
        ]),
        appointments: Stream.value([
          AppointmentModel(
            id: 'a1',
            userId: 'u1',
            fullName: 'Student One',
            scheduledAt: fixedNow,
            scheduledTime: '2:00 PM',
            location: 'PACC Office',
            concern: 'Check-in',
            contactNumber: '09171234567',
            email: 'u1@example.com',
            preferredContactMethod: 'email',
            status: 'confirmed',
            createdAt: fixedNow.subtract(const Duration(hours: 4)),
            parentAppointmentId: 'a0',
          ),
          AppointmentModel(
            id: 'a2',
            userId: 'u1',
            fullName: 'Cancelled Student',
            scheduledAt: fixedNow,
            scheduledTime: '3:00 PM',
            location: 'PACC Office',
            concern: 'Cancelled',
            contactNumber: '09171234567',
            email: 'u1@example.com',
            preferredContactMethod: 'email',
            status: 'cancelled',
            createdAt: fixedNow.subtract(const Duration(hours: 5)),
          ),
        ]),
      );

      for (final width in const [390.0, 768.0, 1280.0]) {
        tester.view.physicalSize = Size(width, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: AdminTheme.data,
            home: Scaffold(
              body: AdminOperationsDashboardPage(
                repository: repo,
                onNavigate: navigated.add,
                clock: () => fixedNow,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        // Empty zero-count action cards and passive metrics are omitted.
        expect(find.text('Active users (last 30 days)'), findsNothing);
        expect(find.text('Full assessments (last 7 days)'), findsNothing);
        expect(find.text('Needs action'), findsNothing);
        // i1 is a raw pending inquiry not yet counselor-processed, so admin openInquiries == 0.
        expect(find.text('Open inquiries'), findsNothing);
        expect(find.text('Open appointments'), findsOneWidget);
        expect(find.text('Incomplete profiles'), findsOneWidget);
        expect(find.text('Schedule overview'), findsOneWidget);
        expect(find.text('7-day appointment schedule'), findsOneWidget);
        expect(find.text('Active Cases'), findsOneWidget);
        expect(find.text('Users by most recent activity day'), findsOneWidget);
        expect(find.text('Appointment status breakdown'), findsOneWidget);
        expect(find.text('Cancelled / declined'), findsOneWidget);
        expect(find.text('Confirmed / upcoming'), findsOneWidget);
        // Cancelled session is excluded from Today's Counseling Schedule and Active Cases.
        expect(find.text('Cancelled Student'), findsNothing);
        expect(find.text('Student One'), findsWidgets);
        expect(find.text('Follow-up'), findsOneWidget);
        // Grounded wording checks.
        expect(
          find.textContaining('recommended for counselor follow-up'),
          findsNothing,
        );
      }

      // Open compact Quick actions dropdown and navigate to Inquiries.
      await tester.tap(find.byKey(const ValueKey('admin-quick-actions-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inquiries').last);
      await tester.pumpAndSettle();
      expect(navigated, contains(AdminPortalPage.inquiries));

      // Tap KPI card to verify click-through navigation.
      await tester.tap(find.text('Open appointments'));
      await tester.pump();
      expect(navigated, contains(AdminPortalPage.appointments));

      // Tap status breakdown item to verify interactive highlight detail.
      await tester.tap(find.text('Cancelled / declined'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Cancelled / declined: 1 of 2 (50%)'),
        findsOneWidget,
      );

      tester.view.reset();
    },
  );

  testWidgets('hides empty metric cards and shows caught-up banner when zero', (
    tester,
  ) async {
    final repo = _FakeDashboardRepository(
      users: Stream.value(const []),
      inquiries: Stream.value(const []),
      assessments: Stream.value(const []),
      appointments: Stream.value(const []),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AdminTheme.data,
        home: Scaffold(
          body: AdminOperationsDashboardPage(
            repository: repo,
            onNavigate: (_) {},
            clock: () => fixedNow,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('admin-all-caught-up')), findsOneWidget);
    expect(find.text('Needs action'), findsNothing);
    expect(find.text('Open appointments'), findsNothing);
    expect(find.text('Open inquiries'), findsNothing);
  });

  testWidgets('distinguishes general stream error from permission-denied', (
    tester,
  ) async {
    final errorRepo = _FakeDashboardRepository(
      users: Stream.error(Exception('network-offline')),
      inquiries: Stream.value(const []),
      assessments: Stream.value(const []),
      appointments: Stream.value(const []),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AdminTheme.data,
        home: Scaffold(
          body: AdminOperationsDashboardPage(
            repository: errorRepo,
            onNavigate: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Unable to load live dashboard data right now'),
      findsOneWidget,
    );
    expect(
      find.textContaining('requires an authenticated staff account'),
      findsNothing,
    );

    final deniedRepo = _FakeDashboardRepository(
      users: Stream.error(Exception('permission-denied')),
      inquiries: Stream.value(const []),
      assessments: Stream.value(const []),
      appointments: Stream.value(const []),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AdminTheme.data,
        home: Scaffold(
          body: AdminOperationsDashboardPage(
            repository: deniedRepo,
            onNavigate: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('requires an authenticated staff account'),
      findsOneWidget,
    );
  });

  testWidgets(
    'sidebar collapse and expand transitions do not resubscribe dashboard streams or overflow',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final usersCtrl = StreamController<List<UserModel>>.broadcast();
      final inquiriesCtrl =
          StreamController<List<AdminInquiryModel>>.broadcast();
      final assessmentsCtrl =
          StreamController<List<AdminAssessmentRecord>>.broadcast();
      final appointmentsCtrl =
          StreamController<List<AppointmentModel>>.broadcast();
      addTearDown(() async {
        await usersCtrl.close();
        await inquiriesCtrl.close();
        await assessmentsCtrl.close();
        await appointmentsCtrl.close();
      });

      final repo = _FakeDashboardRepository(
        users: usersCtrl.stream,
        inquiries: inquiriesCtrl.stream,
        assessments: assessmentsCtrl.stream,
        appointments: appointmentsCtrl.stream,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AdminTheme.data,
          home: AdminPortalHome(repository: repo),
        ),
      );
      usersCtrl.add([
        UserModel(
          id: 'u1',
          email: 'u1@example.com',
          name: 'Student One',
          firstName: 'Student',
          lastName: 'One',
          role: 'student',
          accessRole: AccessRole.appUser,
          lastActiveAt: fixedNow,
        ),
      ]);
      inquiriesCtrl.add(const []);
      assessmentsCtrl.add(const []);
      appointmentsCtrl.add(const []);
      await tester.pumpAndSettle();

      expect(find.text('Loading live operations overview…'), findsNothing);
      final initialUsersCalls = repo.watchUsersCalls;
      final initialInquiriesCalls = repo.watchInquiriesCalls;
      final initialAssessmentsCalls = repo.watchAssessmentsCalls;
      final initialAppointmentsCalls = repo.watchAppointmentsCalls;
      expect(initialUsersCalls, 1);
      expect(initialAssessmentsCalls, 1);

      // Collapse sidebar and step through mid-animation frames.
      await tester.tap(find.byTooltip('Collapse workspace'));
      for (final ms in const [20, 40, 60, 80]) {
        await tester.pump(Duration(milliseconds: ms));
        expect(tester.takeException(), isNull);
        expect(find.text('Loading live operations overview…'), findsNothing);
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Expand sidebar and step through mid-animation frames.
      await tester.tap(find.byTooltip('Expand workspace'));
      for (final ms in const [20, 40, 60, 80]) {
        await tester.pump(Duration(milliseconds: ms));
        expect(tester.takeException(), isNull);
        expect(find.text('Loading live operations overview…'), findsNothing);
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Stream subscriptions must remain stable across sidebar toggles.
      expect(repo.watchUsersCalls, initialUsersCalls);
      expect(repo.watchInquiriesCalls, initialInquiriesCalls);
      expect(repo.watchAssessmentsCalls, initialAssessmentsCalls);
      expect(repo.watchAppointmentsCalls, initialAppointmentsCalls);
    },
  );
}

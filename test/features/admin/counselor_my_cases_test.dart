import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/admin/domain/admin_management_models.dart';
import 'package:mind_mates/features/admin/screens/counselor_workflow_page.dart';
import 'package:mind_mates/features/admin/theme/admin_theme.dart';
import 'package:mind_mates/features/admin/widgets/admin_status_badge.dart';
import 'package:mind_mates/models/appointment_model.dart';
import 'package:mind_mates/models/profile_roles.dart';
import 'package:mind_mates/models/user_model.dart';
import 'package:mind_mates/repositories/admin_portal_repository.dart';
import 'package:mind_mates/repositories/appointment_repository.dart';

class _FakeCaseloadRepository extends AdminPortalRepository {
  _FakeCaseloadRepository(
    this.appointments, {
    this.availableSlots = const [],
    this.colleges = const [],
  });

  final List<AppointmentModel> appointments;
  final List<AppointmentSlot> availableSlots;
  final List<College> colleges;
  int watchUsersCalls = 0;
  int watchAppointmentsCalls = 0;
  final List<Map<String, Object?>> followUpOffers = [];

  @override
  Stream<List<College>> watchColleges() => Stream.value(colleges);

  @override
  Future<List<AppointmentSlot>> getAvailableAppointmentSlots(
    DateTime date,
  ) async => availableSlots;

  @override
  Future<void> offerFollowUp({
    required String appointmentId,
    required String followUpMessage,
    required DateTime followUpSuggestedAt,
    String? exceptionReason,
  }) async {
    followUpOffers.add({
      'appointmentId': appointmentId,
      'followUpMessage': followUpMessage,
      'followUpSuggestedAt': followUpSuggestedAt,
      'exceptionReason': exceptionReason,
    });
  }

  @override
  AccessRole get currentAccessRole => AccessRole.counselor;

  @override
  bool get isSuperAdmin => false;

  @override
  Stream<List<AppointmentModel>> watchMyAssignedAppointments() =>
      Stream.value(appointments);

  @override
  Stream<List<AppointmentModel>> watchAppointments() {
    watchAppointmentsCalls += 1;
    return const Stream.empty();
  }

  @override
  Stream<List<UserModel>> watchUsers() {
    watchUsersCalls += 1;
    return const Stream.empty();
  }
}

AppointmentModel _syntheticAppointment({
  required String id,
  required String userId,
  required String fullName,
  required DateTime scheduledAt,
  required String scheduledTime,
  String status = 'completed',
  String? collegeId,
  String? department,
  String? course,
  DateTime? completedAt,
  bool followUpRecommended = false,
  String followUpStatus = 'none',
  String? followUpMessage,
  DateTime? followUpSuggestedAt,
  String? followUpSuggestedTime,
  String? followUpAppointmentId,
}) => AppointmentModel(
  id: id,
  userId: userId,
  fullName: fullName,
  scheduledAt: scheduledAt,
  scheduledTime: scheduledTime,
  location: 'PACC',
  status: status,
  concern: 'Academic stress',
  contactNumber: '',
  email: '',
  preferredContactMethod: 'email',
  createdAt: scheduledAt.subtract(const Duration(days: 1)),
  collegeId: collegeId,
  department: department,
  course: course,
  completedAt: completedAt,
  followUpRecommended: followUpRecommended,
  followUpStatus: followUpStatus,
  followUpMessage: followUpMessage,
  followUpSuggestedAt: followUpSuggestedAt,
  followUpSuggestedTime: followUpSuggestedTime,
  followUpAppointmentId: followUpAppointmentId,
);

Future<void> _pumpWorkflow(
  WidgetTester tester,
  _FakeCaseloadRepository repo,
  CounselorWorkflowMode mode, {
  Size size = const Size(1400, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AdminTheme.data,
      home: Scaffold(
        body: CounselorWorkflowPage(
          repository: repo,
          mode: mode,
          onOpenAppointments: () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'My Cases shows one newest case card per student when appointments arrive out of order',
    (tester) async {
      final repo = _FakeCaseloadRepository([
        // Older appointment for student-1 arrives first.
        _syntheticAppointment(
          id: 'appt-s1-old',
          userId: 'student-1',
          fullName: 'Ana Cruz',
          scheduledAt: DateTime(2026, 10, 5, 9),
          scheduledTime: '9:00 AM',
          status: 'completed',
        ),
        // Newer appointment for student-1 arrives second.
        _syntheticAppointment(
          id: 'appt-s1-new',
          userId: 'student-1',
          fullName: 'Ana Cruz',
          scheduledAt: DateTime(2026, 11, 20, 14),
          scheduledTime: '2:00 PM',
          status: 'confirmed',
        ),
        _syntheticAppointment(
          id: 'appt-s2',
          userId: 'student-2',
          fullName: 'Ben Santos',
          scheduledAt: DateTime(2026, 11, 18, 10),
          scheduledTime: '10:00 AM',
          status: 'completed',
        ),
      ]);

      await _pumpWorkflow(tester, repo, CounselorWorkflowMode.cases);

      expect(find.text('Ana Cruz'), findsOneWidget);
      expect(find.text('Ben Santos'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.textContaining('2026-11-20'), findsOneWidget);
      expect(find.textContaining('2026-10-05'), findsNothing);
      expect(repo.watchUsersCalls, 0);
      expect(repo.watchAppointmentsCalls, 0);
    },
  );

  testWidgets(
    'Follow-ups shows recommended offered follow-ups and excludes non-follow-up appointments',
    (tester) async {
      final repo = _FakeCaseloadRepository([
        _syntheticAppointment(
          id: 'appt-followup',
          userId: 'student-1',
          fullName: 'Ana Cruz',
          scheduledAt: DateTime(2026, 11, 20, 9),
          scheduledTime: '9:00 AM',
          status: 'completed',
          followUpRecommended: true,
          followUpStatus: 'offered',
        ),
        _syntheticAppointment(
          id: 'appt-regular',
          userId: 'student-2',
          fullName: 'Ben Santos',
          scheduledAt: DateTime(2026, 11, 19, 10),
          scheduledTime: '10:00 AM',
          status: 'confirmed',
          followUpRecommended: false,
          followUpStatus: 'none',
        ),
      ]);

      await _pumpWorkflow(tester, repo, CounselorWorkflowMode.followUps);

      expect(find.text('Ana Cruz'), findsOneWidget);
      expect(find.text('Awaiting Client Response'), findsOneWidget);
      expect(
        find.text(
          'Pending follow-up offer — client has not booked a session yet.',
        ),
        findsOneWidget,
      );
      expect(find.text('Follow-up offered - waiting for client'), findsNothing);
      expect(find.text('Approved'), findsNothing);
      expect(find.text('Follow-up booked'), findsNothing);
      expect(find.text('Ben Santos'), findsNothing);
    },
  );

  testWidgets(
    'Pending follow-up offer uses amber indicator, offer note, and semantics without green styling',
    (tester) async {
      final repo = _FakeCaseloadRepository([
        _syntheticAppointment(
          id: 'appt-offer',
          userId: 'student-1',
          fullName: 'Ana Cruz',
          scheduledAt: DateTime(2026, 11, 20, 9),
          scheduledTime: '9:00 AM',
          status: 'completed',
          followUpRecommended: true,
          followUpStatus: 'offered',
          followUpMessage: 'Please book within the week.',
        ),
      ]);

      await _pumpWorkflow(tester, repo, CounselorWorkflowMode.followUps);

      expect(find.text('Follow-up records'), findsOneWidget);
      expect(find.text('Awaiting client response'), findsOneWidget);
      expect(find.text('Privacy scope'), findsOneWidget);
      expect(find.text('Assigned only'), findsOneWidget);
      expect(find.text('1'), findsNWidgets(2));
      expect(find.text('Awaiting Client Response'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Awaiting Client Response')),
        findsOneWidget,
      );
      final badgeSemantics = tester.widgetList<Semantics>(
        find.descendant(
          of: find.byType(AdminStatusBadge),
          matching: find.byType(Semantics),
        ),
      );
      expect(
        badgeSemantics.any(
          (s) => s.properties.label == 'Awaiting Client Response',
        ),
        isTrue,
      );
      expect(find.byIcon(Icons.hourglass_top_outlined), findsOneWidget);
      expect(
        find.text('Offer note: Please book within the week.'),
        findsOneWidget,
      );

      final badge = tester.widget<AdminStatusBadge>(
        find.byType(AdminStatusBadge),
      );
      expect(badge.presentation.backgroundColor, AdminColors.amberBg);
      expect(badge.presentation.foregroundColor, AdminColors.amberFg);
      expect(badge.presentation.borderColor, AdminColors.amberBorder);
      expect(badge.presentation.backgroundColor, isNot(AdminColors.greenBg));
      expect(badge.presentation.foregroundColor, isNot(AdminColors.greenFg));

      // Verify amber-highlighted card border/surface and absence of green/success containers.
      final containers = tester.widgetList<Container>(find.byType(Container));
      final hasAmberCard = containers.any((container) {
        final decoration = container.decoration;
        if (decoration is! BoxDecoration) return false;
        final border = decoration.border;
        return decoration.color ==
                AdminColors.amberBg.withValues(alpha: 0.28) &&
            border is Border &&
            border.top.color == AdminColors.amberBorder;
      });
      final hasAnyGreenContainer = containers.any((container) {
        final decoration = container.decoration;
        if (decoration is! BoxDecoration) return false;
        return decoration.color == AdminColors.greenBg ||
            decoration.color == AdminColors.success;
      });
      expect(hasAmberCard, isTrue);
      expect(hasAnyGreenContainer, isFalse);

      expect(repo.watchUsersCalls, 0);
      expect(repo.watchAppointmentsCalls, 0);
    },
  );

  testWidgets(
    'Follow-ups distinguishes offered, booked, completed, declined, cancelled, and expired states and sorts pending first',
    (tester) async {
      final repo = _FakeCaseloadRepository([
        _syntheticAppointment(
          id: 'appt-expired',
          userId: 'student-expired',
          fullName: 'Evan Lim',
          scheduledAt: DateTime(2026, 11, 10, 9),
          scheduledTime: '9:00 AM',
          status: 'completed',
          followUpRecommended: true,
          followUpStatus: 'expired',
        ),
        _syntheticAppointment(
          id: 'appt-cancelled',
          userId: 'student-cancelled',
          fullName: 'Cara Reyes',
          scheduledAt: DateTime(2026, 11, 11, 9),
          scheduledTime: '9:00 AM',
          status: 'completed',
          followUpRecommended: true,
          followUpStatus: 'cancelled',
        ),
        _syntheticAppointment(
          id: 'appt-declined',
          userId: 'student-declined',
          fullName: 'Dan Tan',
          scheduledAt: DateTime(2026, 11, 12, 9),
          scheduledTime: '9:00 AM',
          status: 'completed',
          followUpRecommended: true,
          followUpStatus: 'declined',
        ),
        _syntheticAppointment(
          id: 'appt-booked-completed-parent',
          userId: 'student-completed',
          fullName: 'Ben Santos',
          scheduledAt: DateTime(2026, 11, 13, 9),
          scheduledTime: '9:00 AM',
          status: 'completed',
          followUpRecommended: true,
          followUpStatus: 'booked',
          followUpAppointmentId: 'appt-booked-completed-child',
        ),
        _syntheticAppointment(
          id: 'appt-booked-completed-child',
          userId: 'student-completed',
          fullName: 'Ben Santos',
          scheduledAt: DateTime(2026, 11, 16, 10),
          scheduledTime: '10:00 AM',
          status: 'completed',
          followUpRecommended: false,
          followUpStatus: 'none',
        ),
        _syntheticAppointment(
          id: 'appt-booked',
          userId: 'student-booked',
          fullName: 'Faye Cruz',
          scheduledAt: DateTime(2026, 11, 14, 11),
          scheduledTime: '11:00 AM',
          status: 'completed',
          followUpRecommended: true,
          followUpStatus: 'booked',
        ),
        _syntheticAppointment(
          id: 'appt-offered',
          userId: 'student-offered',
          fullName: 'Ana Cruz',
          scheduledAt: DateTime(2026, 11, 20, 14),
          scheduledTime: '2:00 PM',
          status: 'completed',
          followUpRecommended: true,
          followUpStatus: 'offered',
        ),
        _syntheticAppointment(
          id: 'appt-none',
          userId: 'student-none',
          fullName: 'Gino Diaz',
          scheduledAt: DateTime(2026, 11, 21, 15),
          scheduledTime: '3:00 PM',
          status: 'completed',
          followUpRecommended: true,
          followUpStatus: 'none',
        ),
      ]);

      await _pumpWorkflow(tester, repo, CounselorWorkflowMode.followUps);

      expect(find.text('6'), findsOneWidget); // Follow-up records
      expect(find.text('1'), findsOneWidget); // Awaiting client response
      expect(find.text('Gino Diaz'), findsNothing);

      final badges = tester
          .widgetList<AdminStatusBadge>(find.byType(AdminStatusBadge))
          .toList();
      expect(badges.map((b) => b.presentation.label).toList(), [
        'Awaiting Client Response',
        'Booked',
        'Expired',
        'Cancelled',
        'Declined',
        'Completed',
      ]);
      expect(badges[0].presentation.backgroundColor, AdminColors.amberBg);
      expect(badges[1].presentation.backgroundColor, AdminColors.blueBg);
      expect(badges[2].presentation.backgroundColor, AdminColors.neutralBg);
      expect(badges[3].presentation.backgroundColor, AdminColors.neutralBg);
      expect(badges[4].presentation.backgroundColor, AdminColors.neutralBg);
      expect(badges[5].presentation.backgroundColor, AdminColors.greenBg);

      expect(find.text('Client booked a follow-up session.'), findsOneWidget);
      expect(find.text('Follow-up session completed.'), findsOneWidget);
      expect(find.text('Follow-up session was declined.'), findsOneWidget);
      expect(find.text('Follow-up session was cancelled.'), findsOneWidget);
      expect(find.text('Follow-up offer or booking expired.'), findsOneWidget);
    },
  );

  for (final viewport in [
    const Size(390, 844),
    const Size(768, 1024),
    const Size(1280, 900),
  ]) {
    testWidgets(
      'Follow-ups layout renders cleanly without overflow at ${viewport.width.toInt()}x${viewport.height.toInt()}',
      (tester) async {
        final repo = _FakeCaseloadRepository([
          _syntheticAppointment(
            id: 'appt-offered',
            userId: 'student-1',
            fullName: 'Ana Maria Dela Cruz',
            scheduledAt: DateTime(2026, 11, 20, 9),
            scheduledTime: '9:00 AM',
            status: 'completed',
            followUpRecommended: true,
            followUpStatus: 'offered',
            followUpMessage: 'Schedule next check-in before finals.',
          ),
          _syntheticAppointment(
            id: 'appt-booked',
            userId: 'student-2',
            fullName: 'Ben Santos',
            scheduledAt: DateTime(2026, 11, 18, 10),
            scheduledTime: '10:00 AM',
            status: 'completed',
            followUpRecommended: true,
            followUpStatus: 'booked',
          ),
        ]);

        await _pumpWorkflow(
          tester,
          repo,
          CounselorWorkflowMode.followUps,
          size: viewport,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Awaiting Client Response'), findsOneWidget);
        expect(find.text('Booked'), findsOneWidget);
        expect(repo.watchUsersCalls, 0);
        expect(repo.watchAppointmentsCalls, 0);
      },
    );
  }

  testWidgets(
    'Empty My Cases uses truthful college-scoped wording without calling records active',
    (tester) async {
      final repo = _FakeCaseloadRepository(const []);

      await _pumpWorkflow(tester, repo, CounselorWorkflowMode.cases);

      expect(find.text('No active cases'), findsNothing);
      expect(
        find.text('No counseling cases are currently assigned to you.'),
        findsNothing,
      );
      expect(find.text('No cases in your assigned colleges'), findsOneWidget);
      expect(
        find.text('No counseling cases were found for your assigned colleges.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'My Cases offers follow-up with suggested date, time slot, and message for completed cases',
    (tester) async {
      final slotStart = DateTime.now()
          .toUtc()
          .add(const Duration(days: 3))
          .copyWith(hour: 1, minute: 0, second: 0, millisecond: 0, microsecond: 0);
      final repo = _FakeCaseloadRepository(
        [
          _syntheticAppointment(
            id: 'appt-completed',
            userId: 'student-1',
            fullName: 'Ana Cruz',
            scheduledAt: DateTime(2026, 11, 18, 10),
            scheduledTime: '10:00 AM',
            status: 'completed',
          ),
          _syntheticAppointment(
            id: 'appt-confirmed',
            userId: 'student-2',
            fullName: 'Ben Santos',
            scheduledAt: DateTime(2026, 11, 20, 14),
            scheduledTime: '2:00 PM',
            status: 'confirmed',
          ),
        ],
        availableSlots: [
          AppointmentSlot(start: slotStart, label: '9:00 AM'),
        ],
      );

      await _pumpWorkflow(tester, repo, CounselorWorkflowMode.cases);

      // Only the completed case shows the Offer follow-up action.
      expect(find.text('Offer follow-up'), findsOneWidget);

      await tester.tap(find.text('Offer follow-up'));
      await tester.pumpAndSettle();

      expect(find.text('Offer follow-up session'), findsOneWidget);
      expect(find.text('Suggested follow-up schedule (PHT)'), findsOneWidget);

      // Pick date using the Material date picker.
      await tester.tap(find.text('Select date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Choose the loaded time slot.
      await tester.tap(find.byType(DropdownButtonFormField<AppointmentSlot>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('9:00 AM').last);
      await tester.pumpAndSettle();

      // Enter the client follow-up message and submit.
      await tester.enterText(
        find.widgetWithText(TextField, 'Client message'),
        'Let us check in on your coping plan.',
      );
      await tester.tap(find.text('Send follow-up offer'));
      await tester.pumpAndSettle();

      expect(repo.followUpOffers, hasLength(1));
      expect(repo.followUpOffers.first['appointmentId'], 'appt-completed');
      expect(
        repo.followUpOffers.first['followUpMessage'],
        'Let us check in on your coping plan.',
      );
      expect(repo.followUpOffers.first['followUpSuggestedAt'], slotStart);
    },
  );

  testWidgets(
    'Follow-ups displays counselor suggested follow-up date and time',
    (tester) async {
      final repo = _FakeCaseloadRepository([
        _syntheticAppointment(
          id: 'appt-offered-dated',
          userId: 'student-1',
          fullName: 'Ana Cruz',
          scheduledAt: DateTime(2026, 11, 18, 9),
          scheduledTime: '9:00 AM',
          status: 'completed',
          followUpRecommended: true,
          followUpStatus: 'offered',
          followUpMessage: 'Please book this follow-up slot.',
          followUpSuggestedAt: DateTime(2026, 11, 25, 10),
          followUpSuggestedTime: '10:00 AM',
        ),
      ]);

      await _pumpWorkflow(tester, repo, CounselorWorkflowMode.followUps);

      expect(
        find.text('Suggested follow-up: 2026-11-25 · 10:00 AM PHT'),
        findsOneWidget,
      );
      expect(find.text('Edit follow-up'), findsOneWidget);
    },
  );

  testWidgets(
    'My Cases filters by college, recent completed appointments, search, and sort cleanly',
    (tester) async {
      final repo = _FakeCaseloadRepository(
        [
          // Ana has BOTH a recently completed session AND a newer confirmed follow-up.
          _syntheticAppointment(
            id: 'appt-ana-completed',
            userId: 'student-ana',
            fullName: 'Ana Cruz',
            scheduledAt: DateTime(2026, 12, 1, 9),
            scheduledTime: '9:00 AM',
            completedAt: DateTime(2026, 12, 1, 10),
            status: 'completed',
            collegeId: 'col-cite',
            course: 'BS Information Technology',
          ),
          _syntheticAppointment(
            id: 'appt-ana-upcoming',
            userId: 'student-ana',
            fullName: 'Ana Cruz',
            scheduledAt: DateTime(2026, 12, 8, 9),
            scheduledTime: '9:00 AM',
            status: 'confirmed',
            collegeId: 'col-cite',
            course: 'BS Information Technology',
          ),
          // Ben is in CAS with the most recently completed session.
          _syntheticAppointment(
            id: 'appt-ben-completed',
            userId: 'student-ben',
            fullName: 'Ben Santos',
            scheduledAt: DateTime(2026, 12, 3, 10),
            scheduledTime: '10:00 AM',
            completedAt: DateTime(2026, 12, 3, 11),
            status: 'completed',
            collegeId: 'col-cas',
            course: 'BS Psychology',
            followUpRecommended: true,
            followUpStatus: 'offered',
          ),
          // Cara is in CITE with only an active requested appointment.
          _syntheticAppointment(
            id: 'appt-cara-requested',
            userId: 'student-cara',
            fullName: 'Cara Reyes',
            scheduledAt: DateTime(2026, 12, 5, 14),
            scheduledTime: '2:00 PM',
            status: 'requested',
            collegeId: 'col-cite',
            course: 'BS Computer Science',
          ),
        ],
        colleges: const [
          College(
            id: 'col-cite',
            code: 'CITE',
            name: 'College of Information Technology Education',
            active: true,
          ),
          College(
            id: 'col-cas',
            code: 'CAS',
            name: 'College of Arts and Sciences',
            active: true,
          ),
        ],
      );

      await _pumpWorkflow(tester, repo, CounselorWorkflowMode.cases);

      expect(find.byKey(const ValueKey('my-cases-filter-bar')), findsOneWidget);
      expect(find.text('Ana Cruz'), findsOneWidget);
      expect(find.text('Ben Santos'), findsOneWidget);
      expect(find.text('Cara Reyes'), findsOneWidget);
      expect(
        find.textContaining('College of Information Technology Education'),
        findsWidgets,
      );

      // 1) Filter by College -> College of Arts and Sciences.
      await tester.tap(find.byKey(const ValueKey('my-cases-college-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('College of Arts and Sciences').last);
      await tester.pumpAndSettle();

      expect(find.text('Ben Santos'), findsOneWidget);
      expect(find.text('Ana Cruz'), findsNothing);
      expect(find.text('Cara Reyes'), findsNothing);
      expect(find.text('Showing 1 of 3 cases'), findsOneWidget);

      // Clear filters restores all 3 cases.
      await tester.tap(find.byKey(const ValueKey('my-cases-clear-filters')));
      await tester.pumpAndSettle();
      expect(find.text('Ana Cruz'), findsOneWidget);
      expect(find.text('Ben Santos'), findsOneWidget);
      expect(find.text('Cara Reyes'), findsOneWidget);

      // 2) Filter to Recent completed -> includes Ben (Dec 3) AND Ana's completed session (Dec 1), excludes Cara.
      await tester.tap(
        find.byKey(const ValueKey('my-cases-filter-recent-completed')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ben Santos'), findsOneWidget);
      expect(find.text('Ana Cruz'), findsOneWidget);
      expect(find.text('Cara Reyes'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Ben Santos')).dy <
            tester.getTopLeft(find.text('Ana Cruz')).dy,
        isTrue,
      );
      expect(find.textContaining('Completed 2026-12-03'), findsOneWidget);
      expect(find.textContaining('Completed 2026-12-01'), findsOneWidget);

      // 3) Combine Recent completed + Search by name.
      await tester.enterText(
        find.byKey(const ValueKey('my-cases-search-field')),
        'Ana',
      );
      await tester.pumpAndSettle();
      expect(find.text('Ana Cruz'), findsOneWidget);
      expect(find.text('Ben Santos'), findsNothing);

      // 4) Non-matching search shows filtered empty state with Clear filters.
      await tester.enterText(
        find.byKey(const ValueKey('my-cases-search-field')),
        'Nonexistent Student',
      );
      await tester.pumpAndSettle();
      expect(find.text('No matching cases'), findsOneWidget);

      await tester.tap(find.text('Clear filters').last);
      await tester.pumpAndSettle();
      expect(find.text('Cara Reyes'), findsOneWidget);
      expect(repo.watchUsersCalls, 0);
      expect(repo.watchAppointmentsCalls, 0);
    },
  );

  for (final viewport in [
    const Size(390, 844),
    const Size(768, 1024),
    const Size(1280, 900),
  ]) {
    testWidgets(
      'My Cases filter bar renders cleanly without overflow at ${viewport.width.toInt()}x${viewport.height.toInt()}',
      (tester) async {
        final repo = _FakeCaseloadRepository(
          [
            _syntheticAppointment(
              id: 'appt-1',
              userId: 'student-1',
              fullName: 'Morris Jinn Reasonda Guntang',
              scheduledAt: DateTime(2026, 12, 3, 9),
              scheduledTime: '9:00 AM',
              completedAt: DateTime(2026, 12, 3, 10),
              status: 'completed',
              collegeId: 'col-cite',
              course: 'BS Information Technology',
            ),
          ],
          colleges: const [
            College(
              id: 'col-cite',
              code: 'CITE',
              name: 'College of Information Technology Education',
              active: true,
            ),
          ],
        );

        await _pumpWorkflow(
          tester,
          repo,
          CounselorWorkflowMode.cases,
          size: viewport,
        );

        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('my-cases-filter-bar')), findsOneWidget);
      },
    );
  }
}

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/admin/domain/session_evidence.dart';
import 'package:mind_mates/features/admin/screens/admin_portal.dart';
import 'package:mind_mates/models/appointment_model.dart';
import 'package:mind_mates/models/profile_roles.dart';
import 'package:mind_mates/repositories/admin_portal_repository.dart';
import 'package:mind_mates/repositories/appointment_repository.dart';

class _Repository extends AdminPortalRepository {
  _Repository(
    this.records, {
    this.role = AccessRole.appUser,
    this.superAdmin = false,
    this.uid,
  });

  final List<AppointmentModel> records;
  final AccessRole role;
  final bool superAdmin;
  final String? uid;
  String? agreementAction;
  int? agreementRevision;
  bool uploadCalled = false;
  String? downloadedPath;
  String? downloadedAppointmentId;
  Map<String, Object?>? reviewedSubmission;

  @override
  AccessRole get currentAccessRole => role;

  @override
  bool get isSuperAdmin => superAdmin;

  @override
  String? get currentUserId => uid;

  @override
  Future<void> changeAppointmentAgreement(
    AppointmentModel appointment,
    String action,
    String requestId, {
    String? exceptionReason,
  }) async {
    agreementAction = action;
    agreementRevision = appointment.proposalRevision;
  }

  @override
  Future<List<SessionEvidenceAttachment>> uploadClinicalEvidenceFiles({
    required String appointmentId,
    required List<PendingSessionEvidenceFile> files,
  }) async {
    uploadCalled = true;
    return super.uploadClinicalEvidenceFiles(
      appointmentId: appointmentId,
      files: files,
    );
  }

  @override
  Future<void> reviewAppointment({
    required String appointmentId,
    required String action,
    required String reply,
    int? expectedScheduledAt,
    required int expectedScheduleRevision,
    int expectedProposalRevision = 0,
    required String expectedStatus,
    DateTime? proposedScheduledAt,
    String? proposedScheduledTime,
    String? rescheduleReason,
    String? sessionSummary,
    List<SessionEvidenceAttachment> attachments = const [],
    bool offerFollowUp = false,
    String? followUpMessage,
    String? exceptionReason,
  }) async {
    reviewedSubmission = {
      'appointmentId': appointmentId,
      'action': action,
      'sessionSummary': sessionSummary,
      'attachments': attachments,
      'offerFollowUp': offerFollowUp,
      'followUpMessage': followUpMessage,
      'exceptionReason': exceptionReason,
    };
  }

  @override
  Future<SessionEvidenceRecord?> getClinicalSessionEvidence(
    String appointmentId,
  ) async => const SessionEvidenceRecord(
    summary: 'Existing summary',
    attachments: [
      SessionEvidenceAttachment(
        path:
            'counseling_session_files/apt/counselor/0123456789abcdef0123456789abcdef.pdf',
        name: 'Existing worksheet.pdf',
        contentType: 'application/pdf',
        size: 1024,
      ),
    ],
  );

  @override
  Future<Uint8List> getClinicalEvidenceBytes(
    String path, {
    String? appointmentId,
  }) async {
    downloadedPath = path;
    downloadedAppointmentId = appointmentId;
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Stream<List<AppointmentModel>> watchAppointments() => Stream.value(records);

  @override
  Future<List<AppointmentSlot>> getAvailableAppointmentSlots(
    DateTime date,
  ) async => [
    AppointmentSlot(
      start: DateTime(date.year, date.month, date.day, 13),
      label: '1:00 PM',
    ),
  ];
}

void main() {
  testWidgets(
    'completed-session decision preserves summary and file upload only',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final record = _appointment(
        'confirmed',
        DateTime.now().subtract(const Duration(days: 1)),
        'Student A',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminAppointmentsPage(
              repository: _Repository([record], role: AccessRole.counselor),
              onOpenAssessments: null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Needs action'), findsWidgets);
      expect(find.byType(ChoiceChip), findsNothing);
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(find.text('Session summary (internal)'), findsOneWidget);
      expect(find.text('Session attachments'), findsOneWidget);
      expect(find.text('Add images / documents'), findsOneWidget);
      expect(
        find.byKey(const Key('clinical-interview-questions')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('clinical-requirements-checked')),
        findsNothing,
      );
      expect(find.byKey(const Key('clinical-materials-used')), findsNothing);
    },
  );

  testWidgets(
    'PACC reopens its requested-time proposal with a valid counter action',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final record =
          _appointment(
            'requested',
            DateTime.now().add(const Duration(days: 8)),
            'Pending PACC proposal',
          ).copyWith(
            hasScheduleRevision: true,
            proposalRevision: 1,
            proposalStatus: 'pending',
            proposedBy: 'counselor',
            proposedScheduledAt: DateTime.now().add(const Duration(days: 9)),
            proposedScheduledTime: '1:00 PM',
          );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminAppointmentsPage(
              repository: _Repository([record]),
              onOpenAssessments: null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(find.text('Re-schedule appointment'), findsOneWidget);
      expect(find.text('Confirm appointment'), findsNothing);
    },
  );

  testWidgets(
    'PACC accepts a student proposal without moving the current time first',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final record =
          _appointment(
            'confirmed',
            DateTime.now().add(const Duration(days: 8)),
            'Agreement student',
          ).copyWith(
            hasScheduleRevision: true,
            scheduleRevision: 2,
            proposalRevision: 3,
            proposalStatus: 'pending',
            proposedBy: 'student',
            proposedScheduledAt: DateTime.now().add(const Duration(days: 9)),
            proposedScheduledTime: '1:00 PM',
          );
      final repo = _Repository([record]);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminAppointmentsPage(
              repository: repo,
              onOpenAssessments: null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(find.text('Current reserved time'), findsOneWidget);
      expect(find.text('Accept student proposed time'), findsOneWidget);
      await tester.tap(find.text('Send decision'));
      await tester.pumpAndSettle();
      expect(repo.agreementAction, 'accept');
      expect(repo.agreementRevision, 3);
    },
  );

  testWidgets('Admin Appointment categories retain finished archived records', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final future = DateTime.now().add(const Duration(days: 8));
    final records = [
      _appointment('requested', DateTime.now(), 'Request'),
      _appointment('confirmed', future, 'Future one'),
      _appointment('confirmed', future, 'Future two'),
      _appointment('completed', DateTime.now(), 'Finished one'),
      _appointment('no_show', DateTime.now(), 'Finished two'),
      for (var index = 0; index < 89; index++)
        _appointment(
          'completed',
          DateTime.now(),
          'Archived $index',
          archived: true,
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminAppointmentsPage(
            repository: _Repository(records),
            onOpenAssessments: null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Appointment category'), findsNothing);
    expect(find.text('Clear filters'), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('All active'), findsOneWidget);
    expect(find.text('Needs action'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('5'), findsWidgets);
    expect(find.text('90'), findsWidgets);
    expect(find.text('Finished, including archived'), findsOneWidget);
    expect(find.text('Archived 0'), findsNothing);

    await tester.ensureVisible(find.text('Completed'));
    await tester.tap(find.text('Completed'));
    await tester.pumpAndSettle();
    expect(find.text('Archived 0'), findsWidgets);
    expect(find.text('Finished one'), findsWidgets);
    expect(find.byTooltip('Move to history'), findsWidgets);
    expect(find.textContaining('Select finished'), findsOneWidget);
    await tester.ensureVisible(find.byType(Checkbox).first);
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Move to history (1)'), findsOneWidget);

    // Filter bar stays free of Clear filters even when a dropdown filter is active.
    await tester.ensureVisible(find.text('All appointments'));
    await tester.tap(find.text('All appointments'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Initial').last);
    await tester.pumpAndSettle();
    expect(find.text('Clear filters'), findsNothing);

    await tester.ensureVisible(find.text('History'));
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Archived 0'), findsWidgets);
    expect(find.text('Finished one'), findsNothing);
    expect(find.text('Appointment category'), findsNothing);
    expect(find.text('Clear filters'), findsNothing);
    expect(find.byTooltip('Restore from history'), findsNothing);
    expect(find.textContaining('Restore selected'), findsNothing);
    expect(find.byIcon(Icons.unarchive_outlined), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.textContaining('Select finished'), findsNothing);
    expect(find.text('View'), findsWidgets);
    expect(find.text('Review'), findsNothing);
    expect(find.byTooltip('Move to history'), findsNothing);
  });

  testWidgets(
    'reschedule proposals offer available slots instead of manual time entry',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final record = _appointment(
        'requested',
        DateTime.now(),
        'Needs reschedule',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminAppointmentsPage(
              repository: _Repository([record]),
              onOpenAssessments: null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm appointment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Re-schedule appointment').last);
      await tester.pumpAndSettle();

      expect(find.text('Available times'), findsOneWidget);
      expect(find.text('e.g. 2:00 PM'), findsNothing);
    },
  );

  testWidgets(
    'super-admin appointment review is read-only while preserving session documentation viewing',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final confirmed = _appointment(
        'confirmed',
        DateTime.now().subtract(const Duration(days: 1)),
        'Triage Student',
      ).copyWith(hasScheduleRevision: true);
      final completed = _appointment(
        'completed',
        DateTime.now().subtract(const Duration(days: 2)),
        'Completed Student',
      );
      final repo = _Repository(
        [confirmed, completed],
        role: AccessRole.admin,
        superAdmin: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminAppointmentsPage(
              repository: repo,
              onOpenAssessments: null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(find.text('PACC decision'), findsNothing);
      expect(find.text('Send decision'), findsNothing);
      expect(find.text('Add images / documents'), findsNothing);
      expect(find.text('Close'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Completed'));
      await tester.tap(find.text('Completed'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View session documentation'));
      await tester.pumpAndSettle();
      expect(find.text('Existing summary'), findsOneWidget);
      expect(find.text('Existing worksheet.pdf'), findsOneWidget);
      expect(find.byTooltip('Download Existing worksheet.pdf'), findsOneWidget);

      await tester.tap(find.byTooltip('Download Existing worksheet.pdf'));
      await tester.pumpAndSettle();
      expect(repo.downloadedAppointmentId, 'Completed Student');
      expect(
        repo.downloadedPath,
        'counseling_session_files/apt/counselor/0123456789abcdef0123456789abcdef.pdf',
      );
    },
  );

  testWidgets(
    'counselor session completion keeps clinical attachment upload enabled',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final record = _appointment(
        'confirmed',
        DateTime.now().subtract(const Duration(days: 1)),
        'Counselor Student',
      );
      final repo = _Repository(
        [record],
        role: AccessRole.counselor,
        superAdmin: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminAppointmentsPage(
              repository: repo,
              onOpenAssessments: null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(find.text('Session summary (internal)'), findsOneWidget);
      expect(find.text('Session attachments'), findsOneWidget);
      expect(find.text('Add images / documents'), findsOneWidget);
    },
  );

  for (final roleCase in const [
    (label: 'ordinary admin', role: AccessRole.admin, superAdmin: false),
    (
      label: 'PACC operational staff',
      role: AccessRole.portalStaff,
      superAdmin: false,
    ),
  ]) {
    testWidgets(
      '${roleCase.label} opens read-only appointment details without decision controls',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final record = _appointment(
          'confirmed',
          DateTime.now().subtract(const Duration(days: 1)),
          'Scoped Student',
        );
        final repo = _Repository(
          [record],
          role: roleCase.role,
          superAdmin: roleCase.superAdmin,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AdminAppointmentsPage(
                repository: repo,
                onOpenAssessments: null,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final buttonLabel = roleCase.role == AccessRole.admin
            ? 'Review'
            : 'View';
        await tester.tap(find.text(buttonLabel));
        await tester.pumpAndSettle();
        expect(find.text('PACC decision'), findsNothing);
        expect(find.text('Send decision'), findsNothing);
        expect(find.text('Add images / documents'), findsNothing);
        expect(find.text('Close'), findsOneWidget);
      },
    );
  }

  test(
    'AdminPortalRepository restricts clinical attachment uploads to authenticated counselors',
    () async {
      final adminRepo = AdminPortalRepository();
      final file = PendingSessionEvidenceFile(
        name: 'notes.pdf',
        contentType: 'application/pdf',
        bytes: Uint8List.fromList([1, 2, 3]),
      );

      for (final unauthorized in [
        _Repository(const [], role: AccessRole.admin, superAdmin: true),
        _Repository(const [], role: AccessRole.admin, superAdmin: false),
        _Repository(const [], role: AccessRole.portalStaff, superAdmin: false),
        _Repository(const [], role: AccessRole.appUser, superAdmin: false),
      ]) {
        expect(
          () => unauthorized.uploadClinicalEvidenceFiles(
            appointmentId: 'apt-1',
            files: [file],
          ),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              'Clinical session attachment uploads are restricted to assigned college counselors.',
            ),
          ),
        );
      }

      final unauthenticatedCounselor = _Repository(
        const [],
        role: AccessRole.counselor,
        superAdmin: false,
        uid: null,
      );
      expect(
        () => unauthenticatedCounselor.uploadClinicalEvidenceFiles(
          appointmentId: 'apt-1',
          files: [file],
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'Sign in again to upload attachments.',
          ),
        ),
      );
      expect(adminRepo.isSuperAdmin, isFalse);
    },
  );

  testWidgets('Cancelled container and sub-tab display all cancelled records cleanly without ghost counts', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final records = [
      _appointment('requested', DateTime.now(), 'Active Student'),
      _appointment(
        'requested',
        DateTime.now(),
        'Ghost Archived Student',
        archived: true,
      ),
      _appointment('cancelled', DateTime.now(), 'Cancelled Active'),
      _appointment(
        'cancelled',
        DateTime.now(),
        'Cancelled Archived',
        archived: true,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminAppointmentsPage(
            repository: _Repository(records, role: AccessRole.counselor),
            onOpenAssessments: null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Needs action'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Cancelled appointments'), findsOneWidget);
    expect(find.text('Ghost Archived Student'), findsNothing);
    expect(find.text('Showing 1 of 1 appointments'), findsOneWidget);

    await tester.ensureVisible(find.text('Cancelled'));
    await tester.tap(find.text('Cancelled'));
    await tester.pumpAndSettle();

    expect(find.text('Cancelled Active'), findsOneWidget);
    expect(find.text('Cancelled Archived'), findsOneWidget);
    expect(
      find.text('Showing 2 of 2 appointments · includes archived records'),
      findsOneWidget,
    );
  });

  testWidgets('Review dialog blocks confirming when another student is already confirmed on the same slot', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final sharedSlot = DateTime.now().add(const Duration(days: 3));
    final records = [
      _appointment('confirmed', sharedSlot, 'Confirmed Student'),
      _appointment('requested', sharedSlot, 'Requested Student'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminAppointmentsPage(
            repository: _Repository(records, role: AccessRole.counselor),
            onOpenAssessments: null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Requested Student'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Review').first);
    await tester.pumpAndSettle();

    expect(
      find.textContaining('already confirmed for another student (Confirmed Student)'),
      findsOneWidget,
    );
    expect(find.text('Confirm appointment'), findsNothing);
    expect(find.text('Re-schedule appointment'), findsWidgets);
  });
}

AppointmentModel _appointment(
  String status,
  DateTime scheduledAt,
  String name, {
  bool archived = false,
}) => AppointmentModel(
  id: name,
  userId: name,
  fullName: name,
  scheduledAt: scheduledAt,
  scheduledTime: '10:00 AM',
  location: 'PACC',
  status: status,
  concern: '',
  contactNumber: '',
  email: '',
  preferredContactMethod: '',
  createdAt: scheduledAt,
  archivedAt: archived ? scheduledAt : null,
);

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/admin/domain/admin_management_models.dart';
import 'package:mind_mates/features/admin/screens/staff_appointments_page.dart';
import 'package:mind_mates/features/admin/widgets/admin_status_badge.dart';
import 'package:mind_mates/models/appointment_queue_item.dart';
import 'package:mind_mates/repositories/admin_portal_repository.dart';

AppointmentQueueItem _record(
  String id,
  String student,
  String college, {
  String status = 'confirmed',
  DateTime? scheduledAt,
}) => AppointmentQueueItem(
  id: id,
  studentDisplayName: student,
  scheduledAt: scheduledAt ?? DateTime(2026, 11, 18, 9),
  scheduledTime: '9:00 AM',
  status: status,
  isArchived: false,
  assignedCounselor: 'Counselor Test',
  collegeId: college,
);

class _StaffRepo extends AdminPortalRepository {
  int queueCalls = 0;

  @override
  Stream<List<AppointmentQueueItem>> watchPortalAppointmentQueue() {
    queueCalls++;
    return Stream.value([
      _record('a', 'Student Alpha', 'college-a'),
      _record('b', 'Student Beta', 'college-b'),
      _record('c', 'Student Unassigned', ''),
    ]);
  }

  @override
  Stream<List<College>> watchColleges() => Stream.value(const [
    College(id: 'college-a', name: 'College A', code: 'A', active: true),
    College(id: 'college-b', name: 'College B', code: 'B', active: true),
    College(id: 'college-c', name: 'College C', code: 'C', active: true),
  ]);
}

class _UnavailableStaffRepo extends _StaffRepo {
  @override
  Stream<List<AppointmentQueueItem>> watchPortalAppointmentQueue() =>
      Stream<List<AppointmentQueueItem>>.error(
        StateError('Simulated appointment queue access failure'),
      );
}

class _MixedStatusStaffRepo extends _StaffRepo {
  @override
  Stream<List<AppointmentQueueItem>> watchPortalAppointmentQueue() {
    queueCalls++;
    return Stream.value([
      _record(
        'early',
        'Student Early',
        'college-a',
        status: 'requested',
        scheduledAt: DateTime(2026, 11, 10, 9),
      ),
      _record(
        'late',
        'Student Late',
        'college-b',
        status: 'completed',
        scheduledAt: DateTime(2026, 11, 25, 14),
      ),
    ]);
  }
}

void main() {
  testWidgets('appointments keep table and college filters on queue errors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1550, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StaffAppointmentsPage(repository: _UnavailableStaffRepo()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Live appointments could not be loaded'),
      findsOneWidget,
    );
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    expect(find.byType(DataTable), findsOneWidget);
    expect(
      find.text('Appointment data is unavailable, not an empty schedule.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'staff appointment table filters verified college IDs, not free-text guesses',
    (tester) async {
      tester.view.physicalSize = const Size(1550, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = _StaffRepo();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: StaffAppointmentsPage(repository: repo)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DataTable), findsOneWidget);
      expect(find.text('Cancelled 0'), findsOneWidget);
      expect(find.text('3 appointments shown'), findsOneWidget);
      expect(find.text('Student Alpha'), findsOneWidget);
      expect(find.text('Student Beta'), findsOneWidget);
      expect(find.text('Unassigned'), findsOneWidget);

      await tester.tap(find.text('All colleges'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('College A').last);
      await tester.pumpAndSettle();

      expect(find.text('1 appointment shown'), findsOneWidget);
      expect(find.text('Student Alpha'), findsOneWidget);
      expect(find.text('Student Beta'), findsNothing);
      expect(repo.queueCalls, 1);

      // Empty colleges must remain filterable, rather than disappearing.
      await tester.tap(find.text('College A').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('College C').last);
      await tester.pumpAndSettle();
      expect(find.text('No appointments match these filters.'), findsOneWidget);
      expect(repo.queueCalls, 1);
    },
  );

  testWidgets(
    'staff table keeps operational schedule fields with no clinical concern column',
    (tester) async {
      tester.view.physicalSize = const Size(1550, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StaffAppointmentTable(
              items: [_record('a', 'Student Alpha', 'college-a')],
              collegeNames: const {'college-a': 'College A'},
            ),
          ),
        ),
      );
      expect(find.text('College'), findsOneWidget);
      expect(find.text('Service'), findsOneWidget);
      expect(find.text('Date & time'), findsOneWidget);
      expect(find.text('Assigned counselor'), findsOneWidget);
      expect(find.text('Counseling'), findsOneWidget);
      expect(find.text('College A'), findsOneWidget);
      expect(find.byType(AdminStatusBadge), findsOneWidget);
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.text('Concern'), findsNothing);
      expect(find.text('Clinical notes'), findsNothing);
    },
  );

  testWidgets(
    'KPI cards filter appointments, sort toggle flips order, and reset clears filters',
    (tester) async {
      tester.view.physicalSize = const Size(1550, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = _MixedStatusStaffRepo();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: StaffAppointmentsPage(repository: repo)),
        ),
      );
      await tester.pumpAndSettle();

      // Default sort: soonest first (Student Early above Student Late).
      expect(
        tester.getTopLeft(find.text('Student Early')).dy,
        lessThan(tester.getTopLeft(find.text('Student Late')).dy),
      );

      // Toggle sort to latest first.
      await tester.tap(find.byKey(const Key('staff-appointments-sort-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('Latest first'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Student Late')).dy,
        lessThan(tester.getTopLeft(find.text('Student Early')).dy),
      );

      // Tap Completed KPI card to filter down to completed appointments.
      await tester.tap(
        find.byKey(const Key('staff-appointments-kpi-Completed')),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 appointment shown'), findsOneWidget);
      expect(find.text('Student Late'), findsOneWidget);
      expect(find.text('Student Early'), findsNothing);

      // Reset filters restores all records and default sort order.
      await tester.tap(
        find.byKey(const Key('staff-appointments-reset-filters')),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 appointments shown'), findsOneWidget);
      expect(find.text('Soonest first'), findsOneWidget);
      expect(find.text('Student Early'), findsOneWidget);
      expect(find.text('Student Late'), findsOneWidget);
      expect(repo.queueCalls, 1);
    },
  );

  testWidgets('appointments page renders cleanly on narrow viewports without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(520, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StaffAppointmentsPage(repository: _StaffRepo())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DataTable), findsOneWidget);
    expect(find.text('3 appointments shown'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/admin/screens/admin_portal.dart';
import 'package:mind_mates/features/admin/screens/staff_operations_dashboard.dart';
import 'package:mind_mates/models/appointment_queue_item.dart';
import 'package:mind_mates/models/pacc_availability_model.dart';
import 'package:mind_mates/repositories/admin_portal_repository.dart';

class _StaffDashboardRepository extends AdminPortalRepository {
  _StaffDashboardRepository(this.source);

  final Stream<List<AppointmentQueueItem>> source;

  @override
  Stream<List<AppointmentQueueItem>> watchPortalAppointmentQueue() => source;

  @override
  Stream<PaccAvailabilityModel?> watchPaccAvailability() =>
      Stream.value(null);
}

void main() {
  testWidgets('dashboard calendar remains visible when queue stream fails',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = _StaffDashboardRepository(
      Stream<List<AppointmentQueueItem>>.error(
        StateError('Simulated unavailable schedule'),
      ),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StaffOperationsDashboardPage(
          repository: repo,
          onNavigate: (AdminPortalPage _) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Appointment calendar'), findsOneWidget);
    expect(find.byTooltip('Next month'), findsOneWidget);
    expect(find.textContaining('Live appointments could not be loaded'),
        findsOneWidget);
    expect(find.textContaining('Testing schedules not yet connected'),
        findsNothing);
  });

  testWidgets('dashboard calendar plots both counseling and testing queue items',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final today = DateTime.now();
    final scheduled = DateTime(today.year, today.month, today.day, 10);
    final repo = _StaffDashboardRepository(
      Stream.value([
        AppointmentQueueItem(
          id: 'appt-1',
          kind: 'counseling',
          studentDisplayName: 'Student Counseling',
          scheduledAt: scheduled,
          scheduledTime: '10:00 AM',
          status: 'confirmed',
          isArchived: false,
          assignedCounselor: 'Counselor Rivera',
          collegeId: 'college-eng',
        ),
        AppointmentQueueItem(
          id: 'testing_inq-1',
          kind: 'testing',
          studentDisplayName: 'Student Testing',
          scheduledAt: scheduled.add(const Duration(hours: 2)),
          scheduledTime: '12:00 PM',
          status: 'confirmed',
          isArchived: false,
          assignedCounselor: 'Counselor Silva',
          collegeId: 'college-eng',
        ),
      ]),
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StaffOperationsDashboardPage(
          repository: repo,
          onNavigate: (AdminPortalPage _) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('1 counseling'), findsOneWidget);
    expect(find.text('1 testing'), findsOneWidget);
  });

  testWidgets('dashboard calendar renders with no appointments',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = _StaffDashboardRepository(
      Stream.value(const <AppointmentQueueItem>[]),
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StaffOperationsDashboardPage(
          repository: repo,
          onNavigate: (AdminPortalPage _) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Appointment calendar'), findsOneWidget);
    expect(find.byTooltip('Next month'), findsOneWidget);
    expect(find.textContaining('Live appointments could not be loaded'),
        findsNothing);
  });
}

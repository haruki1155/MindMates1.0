import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/admin/widgets/staff_schedule_calendar.dart';
import 'package:mind_mates/models/appointment_queue_item.dart';
import 'package:mind_mates/models/pacc_availability_model.dart';

AppointmentQueueItem _counseling({
  required String id,
  required String status,
  String collegeId = 'college-eng',
  String studentDisplayName = 'Student test record',
}) => AppointmentQueueItem(
  id: id,
  studentDisplayName: studentDisplayName,
  scheduledAt: DateTime(2026, 11, 16, 9),
  scheduledTime: '9:00 AM',
  status: status,
  isArchived: false,
  assignedCounselor: 'Counselor Rivera',
  collegeId: collegeId,
);

PaccAvailabilityModel _sampleAvailability() => PaccAvailabilityModel.v2(
  weekdays: {
    for (var day = 1; day <= 7; day++)
      day: day <= 5
          ? const PaccDaySchedule(
              enabled: true,
              opensAt: '08:00',
              closesAt: '17:00',
              presence: CounselorPresence.inOffice,
              appointmentsEnabled: true,
              acceptsWalkIns: true,
            )
          : PaccDaySchedule.closed,
  },
  overrides: const [],
);

void main() {
  testWidgets(
    'calendar plots confirmed counseling count and expands full details on hover',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StaffScheduleCalendar(
                counselingAppointments: [
                  _counseling(id: 'first', status: 'confirmed'),
                  _counseling(id: 'second', status: 'completed'),
                  _counseling(id: 'cancelled', status: 'cancelled'),
                ],
                collegeNames: const {'college-eng': 'College of Engineering'},
                availability: _sampleAvailability(),
                initialMonth: DateTime(2026, 11, 1),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final day = find.byKey(const Key('staff-day-2026-11-16'));
      expect(day, findsOneWidget);
      expect(find.text('2 counseling'), findsOneWidget);

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);

      await gesture.moveTo(tester.getCenter(day));
      await tester.pumpAndSettle();

      final hoverCard = find.byKey(
        const Key('staff-day-hover-card-2026-11-16'),
      );
      expect(hoverCard, findsOneWidget);
      expect(
        find.descendant(
          of: hoverCard,
          matching: find.text('9:00 AM · Counseling · Counselor Rivera'),
        ),
        findsNWidgets(2),
      );
      expect(
        find.descendant(
          of: hoverCard,
          matching: find.text('Student test record'),
        ),
        findsNWidgets(2),
      );
      expect(
        find.descendant(
          of: hoverCard,
          matching: find.text('College of Engineering'),
        ),
        findsNWidgets(2),
      );
      expect(
        find.descendant(
          of: hoverCard,
          matching: find.textContaining('PACC Open · 8:00 AM – 5:00 PM'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('college-eng'), findsNothing);

      // Hover an empty date and verify compact empty expansion.
      final emptyDate = find.byKey(const Key('staff-day-2026-11-17'));
      await gesture.moveTo(tester.getCenter(emptyDate));
      await tester.pumpAndSettle();
      final emptyHoverCard = find.byKey(
        const Key('staff-day-hover-card-2026-11-17'),
      );
      expect(emptyHoverCard, findsOneWidget);
      expect(
        find.descendant(
          of: emptyHoverCard,
          matching: find.text('No scheduled appointments on this date.'),
        ),
        findsOneWidget,
      );

      // Moving pointer away dismisses the hover overlay cleanly.
      await gesture.moveTo(Offset.zero);
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(emptyHoverCard, findsNothing);

      // Tapping pins details below the calendar.
      await tester.ensureVisible(day);
      await tester.tap(day);
      await tester.pumpAndSettle();
      expect(
        find.text('9:00 AM · Counseling · Counselor Rivera'),
        findsNWidgets(2),
      );
      expect(
        find.textContaining('Testing schedules not yet connected'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Testing dates are currently arranged outside MindMate'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'calendar accepts verified testing entries when a trusted source is connected',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StaffScheduleCalendar(
                counselingAppointments: [
                  _counseling(id: 'first', status: 'confirmed'),
                ],
                testingSchedulesConnected: true,
                testingAppointments: [
                  StaffScheduleEntry(
                    id: 'testing-1',
                    scheduledAt: DateTime(2026, 11, 16, 11),
                    kind: StaffScheduleKind.testing,
                    timeLabel: '11:00 AM',
                    assignedCounselor: 'Counselor Silva',
                    status: 'confirmed',
                  ),
                ],
                initialMonth: DateTime(2026, 11, 1),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 counseling'), findsOneWidget);
      expect(find.text('1 testing'), findsOneWidget);
      final day = find.byKey(const Key('staff-day-2026-11-16'));
      await tester.ensureVisible(day);
      await tester.tap(day);
      await tester.pumpAndSettle();
      expect(find.text('11:00 AM · Testing · Counselor Silva'), findsOneWidget);
      expect(
        find.textContaining('Testing dates are currently arranged outside MindMate'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'calendar includes requested appointments as pending, not confirmed',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StaffScheduleCalendar(
                counselingAppointments: [
                  _counseling(
                    id: 'pending-1',
                    status: 'requested',
                    collegeId: 'unknown-raw-college-id',
                  ),
                  _counseling(id: 'confirmed-1', status: 'confirmed'),
                  _counseling(id: 'cancelled-1', status: 'cancelled'),
                ],
                initialMonth: DateTime(2026, 11, 1),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 counseling'), findsOneWidget);
      expect(find.text('1 pending'), findsOneWidget);

      final day = find.byKey(const Key('staff-day-2026-11-16'));
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(tester.getCenter(day));
      await tester.pumpAndSettle();

      final hoverCard = find.byKey(
        const Key('staff-day-hover-card-2026-11-16'),
      );
      expect(hoverCard, findsOneWidget);
      expect(
        find.descendant(
          of: hoverCard,
          matching: find.textContaining('Pending (unconfirmed)'),
        ),
        findsOneWidget,
      );
      // Never leak raw collegeId when unresolved.
      expect(find.textContaining('unknown-raw-college-id'), findsNothing);
      expect(
        find.descendant(
          of: hoverCard,
          matching: find.text('College not available'),
        ),
        findsAtLeastNWidgets(1),
      );

      await gesture.moveTo(Offset.zero);
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();

      await tester.ensureVisible(day);
      await tester.tap(day);
      await tester.pumpAndSettle();
      expect(find.textContaining('Pending (unconfirmed)'), findsOneWidget);
    },
  );

  testWidgets(
    'calendar changes months and scrolls on a short viewport without overflow',
    (tester) async {
      // StaffOperationsDashboardPage hosts the reusable calendar inside
      // SingleChildScrollView. Match that production layout on the default
      // 800x600 test viewport rather than constraining a tall Column directly.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StaffScheduleCalendar(
                counselingAppointments: const [],
                initialMonth: DateTime(2026, 11, 1),
              ),
            ),
          ),
        ),
      );
      expect(find.text('November 2026'), findsOneWidget);
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      final emptyDay = find.text(
        'No confirmed counseling appointments on this date.',
      );
      await tester.ensureVisible(emptyDay);
      await tester.pumpAndSettle();
      expect(emptyDay, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'hover card stays open when cursor moves onto it and Pin date selects that date',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StaffScheduleCalendar(
                counselingAppointments: [
                  _counseling(id: 'first', status: 'confirmed'),
                ],
                collegeNames: const {'college-eng': 'College of Engineering'},
                initialMonth: DateTime(2026, 11, 1),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final day = find.byKey(const Key('staff-day-2026-11-16'));
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);

      await gesture.moveTo(tester.getCenter(day));
      await tester.pumpAndSettle();

      final hoverCard = find.byKey(
        const Key('staff-day-hover-card-2026-11-16'),
      );
      expect(hoverCard, findsOneWidget);

      // Glide cursor onto the expanded card itself; it must remain open past the grace period.
      await gesture.moveTo(tester.getCenter(hoverCard));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(hoverCard, findsOneWidget);

      // Clicking Pin date pins the date details below and closes the hover overlay.
      final pinButton = find.descendant(
        of: hoverCard,
        matching: find.text('Pin date'),
      );
      expect(pinButton, findsOneWidget);
      await tester.tap(pinButton);
      await tester.pumpAndSettle();

      expect(hoverCard, findsNothing);
      expect(find.textContaining('Mon, Nov 16'), findsOneWidget);
      expect(
        find.text('9:00 AM · Counseling · Counselor Rivera'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'compact calendar handles counseling, pending, and testing pills without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(520, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StaffScheduleCalendar(
                counselingAppointments: [
                  _counseling(id: 'confirmed-1', status: 'confirmed'),
                  _counseling(id: 'pending-1', status: 'requested'),
                ],
                testingSchedulesConnected: true,
                testingAppointments: [
                  StaffScheduleEntry(
                    id: 'testing-1',
                    scheduledAt: DateTime(2026, 11, 16, 11),
                    kind: StaffScheduleKind.testing,
                    timeLabel: '11:00 AM',
                    assignedCounselor: 'Counselor Silva',
                    status: 'confirmed',
                  ),
                ],
                initialMonth: DateTime(2026, 11, 1),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 C'), findsOneWidget);
      expect(find.text('1 P'), findsOneWidget);
      expect(find.text('1 T'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'calendar maps projected testing queue items via StaffScheduleEntry.fromTesting and shows details on hover',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final testingQueueItem = AppointmentQueueItem.fromJson({
        'id': 'testing_inq-42',
        'kind': 'testing',
        'studentDisplayName': 'Student testing record',
        'scheduledAt': DateTime(2026, 11, 16, 13, 30),
        'scheduledTime': '1:30 PM',
        'status': 'confirmed',
        'isArchived': false,
        'assignedCounselor': 'Counselor Mendoza',
        'collegeId': 'college-eng',
      });
      expect(testingQueueItem.isTesting, isTrue);

      final counselingQueueItem = AppointmentQueueItem.fromJson({
        'id': 'appt-1',
        'studentDisplayName': 'Student counseling record',
        'scheduledAt': DateTime(2026, 11, 16, 9),
        'scheduledTime': '9:00 AM',
        'status': 'confirmed',
        'isArchived': false,
        'assignedCounselor': 'Counselor Rivera',
        'collegeId': 'college-eng',
      });
      expect(counselingQueueItem.isTesting, isFalse);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StaffScheduleCalendar(
                counselingAppointments: [counselingQueueItem],
                testingSchedulesConnected: true,
                testingAppointments: [
                  StaffScheduleEntry.fromTesting(testingQueueItem),
                ],
                collegeNames: const {'college-eng': 'College of Engineering'},
                initialMonth: DateTime(2026, 11, 1),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 counseling'), findsOneWidget);
      expect(find.text('1 testing'), findsOneWidget);

      final day = find.byKey(const Key('staff-day-2026-11-16'));
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(tester.getCenter(day));
      await tester.pumpAndSettle();

      final hoverCard = find.byKey(
        const Key('staff-day-hover-card-2026-11-16'),
      );
      expect(hoverCard, findsOneWidget);
      expect(
        find.descendant(
          of: hoverCard,
          matching: find.text('1:30 PM · Testing · Counselor Mendoza'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: hoverCard,
          matching: find.text('9:00 AM · Counseling · Counselor Rivera'),
        ),
        findsOneWidget,
      );
    },
  );
}

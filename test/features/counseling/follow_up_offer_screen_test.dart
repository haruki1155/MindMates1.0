import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/counseling/screens/follow_up_offer_screen.dart';
import 'package:mind_mates/features/counseling/widgets/appointment_details_sheet.dart';
import 'package:mind_mates/models/appointment_model.dart';
import 'package:mind_mates/providers/appointment_provider.dart';
import 'package:mind_mates/repositories/appointment_repository.dart';
import 'package:provider/provider.dart';

void main() {
  final fixedNow = DateTime.utc(2026, 12, 3, 1); // Dec 3, 2026 9:00 AM PHT
  final suggestedAt = DateTime.utc(2026, 12, 10, 2); // Dec 10, 2026 10:00 AM PHT
  final altSlotAt = DateTime.utc(2026, 12, 10, 6); // Dec 10, 2026 2:00 PM PHT

  AppointmentModel buildOfferedParent({
    String id = 'parent-1',
    DateTime? followUpSuggestedAt,
    String? followUpSuggestedTime = '10:00 AM',
    String followUpStatus = 'offered',
    bool followUpRecommended = true,
    String? followUpAppointmentId,
    String? followUpMessage = 'Let us check in on your coping plan next week.',
  }) {
    return AppointmentModel(
      id: id,
      userId: 'user_1',
      fullName: 'Dela Cruz, Ana',
      age: 20,
      address: 'Urdaneta City',
      contactNumber: '09123456789',
      email: 'ana@example.com',
      facebook: 'ana.fb',
      sex: 'Female',
      course: 'BS Information Technology',
      yearLevel: 'Third Year',
      preferredContactMethod: 'Email',
      therapyBefore: 'No',
      concern: 'Managing exam stress',
      bestTime: 'Morning',
      scheduledAt: DateTime.utc(2026, 12, 1, 2),
      scheduledTime: '10:00 AM',
      location: 'PACC Office, 2nd Floor, Main Building',
      status: 'completed',
      counselorName: 'Counselor Reyes',
      createdAt: DateTime.utc(2026, 11, 25, 2),
      department: 'College of Information Technology',
      followUpRecommended: followUpRecommended,
      followUpMessage: followUpMessage,
      followUpStatus: followUpStatus,
      followUpAppointmentId: followUpAppointmentId,
      followUpSuggestedAt: followUpSuggestedAt,
      followUpSuggestedTime: followUpSuggestedTime,
    );
  }

  testWidgets(
    'accepts counselor suggested schedule directly and updates parent follow-up status',
    (tester) async {
      final parent = buildOfferedParent(followUpSuggestedAt: suggestedAt);
      final repository = _FakeFollowUpAppointmentRepository(
        appointments: [parent],
        slotsByDay: {
          '2026-12-10': [
            AppointmentSlot(start: suggestedAt, label: '10:00 AM'),
            AppointmentSlot(start: altSlotAt, label: '02:00 PM'),
          ],
        },
      );
      final provider = AppointmentProvider(repository);
      await provider.loadAppointments('user_1');

      await tester.pumpWidget(
        _wrap(
          provider,
          FollowUpOfferScreen(
            appointment: parent,
            nowProvider: () => fixedNow,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Follow-up session offer'), findsOneWidget);
      expect(
        find.text('Let us check in on your coping plan next week.'),
        findsOneWidget,
      );
      expect(find.text('Counselor Reyes'), findsOneWidget);
      expect(find.text('Available'), findsOneWidget);

      final acceptButton = find.byKey(const ValueKey('accept-follow-up-button'));
      expect(acceptButton, findsOneWidget);
      await tester.tap(acceptButton);
      await tester.pumpAndSettle();

      expect(repository.createdAppointments, hasLength(1));
      final created = repository.createdAppointments.single;
      expect(created.parentAppointmentId, 'parent-1');
      expect(created.scheduledAt, suggestedAt);
      expect(created.scheduledTime, '10:00 AM');
      expect(created.concern, 'Managing exam stress');
      expect(created.contactNumber, '09123456789');
      expect(created.course, 'BS Information Technology');
      expect(repository.lastRequestId, startsWith('followup_'));

      // Confirmation view is shown and provider state reflects booked parent.
      expect(find.text('Follow-up accepted!'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('view-accepted-follow-up-details')),
        findsOneWidget,
      );
      final updatedParent = provider.appointments.firstWhere(
        (item) => item.id == 'parent-1',
      );
      expect(updatedParent.followUpStatus, 'booked');
      expect(updatedParent.followUpAppointmentId, 'child-1');
      expect(updatedParent.hasAvailableFollowUpOffer, isFalse);
    },
  );

  testWidgets(
    'shows alternative date picker when suggested schedule is unavailable and lets user accept another slot',
    (tester) async {
      final parent = buildOfferedParent(followUpSuggestedAt: suggestedAt);
      final repository = _FakeFollowUpAppointmentRepository(
        appointments: [parent],
        slotsByDay: {
          // Suggested 10:00 AM slot is gone; 2:00 PM is open.
          '2026-12-10': [
            AppointmentSlot(start: altSlotAt, label: '02:00 PM'),
          ],
          '2026-12-04': [
            AppointmentSlot(
              start: DateTime.utc(2026, 12, 4, 3),
              label: '11:00 AM',
            ),
          ],
        },
      );
      final provider = AppointmentProvider(repository);
      await provider.loadAppointments('user_1');

      await tester.pumpWidget(
        _wrap(
          provider,
          FollowUpOfferScreen(
            appointment: parent,
            nowProvider: () => fixedNow,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('suggested schedule is no longer available'),
        findsOneWidget,
      );
      final acceptWidget = tester.widget<FilledButton>(
        find.byKey(const ValueKey('accept-follow-up-button')),
      );
      expect(acceptWidget.onPressed, isNull);

      // Pick date Dec 4, 2026 from date picker.
      await tester.ensureVisible(
        find.byKey(const ValueKey('follow-up-pick-date')),
      );
      await tester.tap(find.byKey(const ValueKey('follow-up-pick-date')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('4'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('11:00 AM'), findsOneWidget);
      await tester.ensureVisible(find.text('11:00 AM'));
      await tester.tap(find.text('11:00 AM'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('accept-follow-up-button')));
      await tester.pumpAndSettle();

      expect(repository.createdAppointments, hasLength(1));
      expect(repository.createdAppointments.single.scheduledTime, '11:00 AM');
      expect(
        repository.createdAppointments.single.parentAppointmentId,
        'parent-1',
      );
      expect(find.text('Follow-up accepted!'), findsOneWidget);
    },
  );

  testWidgets(
    'blocks acceptance when the user already has another active appointment',
    (tester) async {
      final parent = buildOfferedParent(followUpSuggestedAt: suggestedAt);
      final active = AppointmentModel(
        id: 'active-1',
        userId: 'user_1',
        fullName: 'Dela Cruz, Ana',
        scheduledAt: DateTime.utc(2026, 12, 8, 2),
        scheduledTime: '10:00 AM',
        location: 'PACC Office',
        status: 'confirmed',
        concern: 'Current session',
        contactNumber: '09123456789',
        email: 'ana@example.com',
        preferredContactMethod: 'Email',
        createdAt: DateTime.utc(2026, 12, 2, 2),
      );
      final repository = _FakeFollowUpAppointmentRepository(
        appointments: [parent, active],
        slotsByDay: {
          '2026-12-10': [
            AppointmentSlot(start: suggestedAt, label: '10:00 AM'),
          ],
        },
      );
      final provider = AppointmentProvider(repository);
      await provider.loadAppointments('user_1');

      await tester.pumpWidget(
        _wrap(
          provider,
          FollowUpOfferScreen(
            appointment: parent,
            nowProvider: () => fixedNow,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('You already have an active appointment'),
        findsOneWidget,
      );
      final acceptButton = tester.widget<FilledButton>(
        find.byKey(const ValueKey('accept-follow-up-button')),
      );
      expect(acceptButton.onPressed, isNull);
    },
  );

  testWidgets(
    'shows already accepted view with linked follow-up details when offer was previously booked',
    (tester) async {
      final parent = buildOfferedParent(
        followUpSuggestedAt: suggestedAt,
        followUpStatus: 'booked',
        followUpAppointmentId: 'child-1',
      );
      final linkedChild = AppointmentModel(
        id: 'child-1',
        userId: 'user_1',
        fullName: 'Dela Cruz, Ana',
        scheduledAt: suggestedAt,
        scheduledTime: '10:00 AM',
        location: 'PACC Office, 2nd Floor, Main Building',
        status: 'requested',
        concern: 'Managing exam stress',
        contactNumber: '09123456789',
        email: 'ana@example.com',
        preferredContactMethod: 'Email',
        createdAt: DateTime.utc(2026, 12, 3, 2),
        parentAppointmentId: 'parent-1',
      );
      final repository = _FakeFollowUpAppointmentRepository(
        appointments: [parent, linkedChild],
      );
      final provider = AppointmentProvider(repository);
      await provider.loadAppointments('user_1');

      await tester.pumpWidget(
        _wrap(
          provider,
          FollowUpOfferScreen(
            appointment: parent,
            nowProvider: () => fixedNow,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('follow-up-already-accepted-card')),
        findsOneWidget,
      );
      expect(find.text('Your follow-up session is booked'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('open-booked-follow-up-details')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('accept-follow-up-button')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'AppointmentDetailsSheet without onBookAppointment shows Accept Follow-Up CTA opening FollowUpOfferScreen',
    (tester) async {
      final parent = buildOfferedParent(followUpSuggestedAt: suggestedAt);
      final repository = _FakeFollowUpAppointmentRepository(
        appointments: [parent],
        slotsByDay: {
          '2026-12-10': [
            AppointmentSlot(start: suggestedAt, label: '10:00 AM'),
          ],
        },
      );
      final provider = AppointmentProvider(repository);
      await provider.loadAppointments('user_1');

      await tester.pumpWidget(
        _wrap(
          provider,
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () =>
                      showAppointmentDetailsSheet(context, parent),
                  child: const Text('Open details'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open details'));
      await tester.pumpAndSettle();

      expect(find.text('Follow-up offered'), findsOneWidget);
      expect(find.text('Awaiting your acceptance'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('appointment-details-accept-follow-up')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('appointment-details-accept-follow-up')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('follow-up-offer-page')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'handles narrow screen and large text without overflow',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final parent = buildOfferedParent(followUpSuggestedAt: suggestedAt);
      final repository = _FakeFollowUpAppointmentRepository(
        appointments: [parent],
        slotsByDay: {
          '2026-12-10': [
            AppointmentSlot(start: suggestedAt, label: '10:00 AM'),
          ],
        },
      );
      final provider = AppointmentProvider(repository);
      await provider.loadAppointments('user_1');

      await tester.pumpWidget(
        _wrap(
          provider,
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.35)),
            child: FollowUpOfferScreen(
              appointment: parent,
              nowProvider: () => fixedNow,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('accept-follow-up-button')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'supports completion-time follow-up offer without a suggested schedule',
    (tester) async {
      final parent = buildOfferedParent(
        followUpSuggestedAt: null,
        followUpSuggestedTime: null,
      );
      final repository = _FakeFollowUpAppointmentRepository(
        appointments: [parent],
        slotsByDay: {
          '2026-12-04': [
            AppointmentSlot(
              start: DateTime.utc(2026, 12, 4, 2),
              label: '10:00 AM',
            ),
          ],
        },
      );
      final provider = AppointmentProvider(repository);
      await provider.loadAppointments('user_1');

      await tester.pumpWidget(
        _wrap(
          provider,
          FollowUpOfferScreen(
            appointment: parent,
            nowProvider: () => fixedNow,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('follow-up-pick-date')), findsOneWidget);
      final acceptBeforePick = tester.widget<FilledButton>(
        find.byKey(const ValueKey('accept-follow-up-button')),
      );
      expect(acceptBeforePick.onPressed, isNull);

      await tester.ensureVisible(
        find.byKey(const ValueKey('follow-up-pick-date')),
      );
      await tester.tap(find.byKey(const ValueKey('follow-up-pick-date')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('4'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('10:00 AM'));
      await tester.tap(find.text('10:00 AM'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('accept-follow-up-button')));
      await tester.pumpAndSettle();

      expect(repository.createdAppointments, hasLength(1));
      expect(find.text('Follow-up accepted!'), findsOneWidget);
    },
  );

  testWidgets(
    'shows error and opens alternative picker if slot is taken during acceptance',
    (tester) async {
      final parent = buildOfferedParent(followUpSuggestedAt: suggestedAt);
      final repository = _FakeFollowUpAppointmentRepository(
        appointments: [parent],
        slotsByDay: {
          '2026-12-10': [
            AppointmentSlot(start: suggestedAt, label: '10:00 AM'),
          ],
        },
        failCreateWith: FirebaseFunctionsException(
          code: 'already-exists',
          message:
              'This time is no longer available. Please choose another schedule.',
        ),
      );
      final provider = AppointmentProvider(repository);
      await provider.loadAppointments('user_1');

      await tester.pumpWidget(
        _wrap(
          provider,
          FollowUpOfferScreen(
            appointment: parent,
            nowProvider: () => fixedNow,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('accept-follow-up-button')));
      await tester.pumpAndSettle();

      expect(find.text('Follow-up accepted!'), findsNothing);
      expect(
        find.text(
          'This time is no longer available. Please choose another schedule.',
        ),
        findsWidgets,
      );
      expect(find.byKey(const ValueKey('follow-up-pick-date')), findsOneWidget);
    },
  );

  testWidgets(
    'switches between alternative schedule picker and counselor suggested schedule',
    (tester) async {
      final parent = buildOfferedParent(followUpSuggestedAt: suggestedAt);
      final repository = _FakeFollowUpAppointmentRepository(
        appointments: [parent],
        slotsByDay: {
          '2026-12-10': [
            AppointmentSlot(start: suggestedAt, label: '10:00 AM'),
          ],
        },
      );
      final provider = AppointmentProvider(repository);
      await provider.loadAppointments('user_1');

      await tester.pumpWidget(
        _wrap(
          provider,
          FollowUpOfferScreen(
            appointment: parent,
            nowProvider: () => fixedNow,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('choose-different-schedule')),
      );
      await tester.tap(find.byKey(const ValueKey('choose-different-schedule')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('follow-up-pick-date')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('use-suggested-schedule')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('use-suggested-schedule')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('follow-up-pick-date')), findsNothing);
      final acceptButton = tester.widget<FilledButton>(
        find.byKey(const ValueKey('accept-follow-up-button')),
      );
      expect(acceptButton.onPressed, isNotNull);
    },
  );
}

Widget _wrap(AppointmentProvider provider, Widget child) {
  return ChangeNotifierProvider<AppointmentProvider>.value(
    value: provider,
    child: MaterialApp(
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: inner!,
      ),
      home: child,
    ),
  );
}

class _FakeFollowUpAppointmentRepository implements AppointmentRepository {
  _FakeFollowUpAppointmentRepository({
    List<AppointmentModel>? appointments,
    Map<String, List<AppointmentSlot>>? slotsByDay,
    this.failCreateWith,
  }) : _appointments = List<AppointmentModel>.of(appointments ?? const []),
       _slotsByDay = slotsByDay ?? const {};

  final List<AppointmentModel> _appointments;
  final Map<String, List<AppointmentSlot>> _slotsByDay;
  final Object? failCreateWith;
  final List<AppointmentModel> createdAppointments = [];
  String? lastRequestId;
  int _nextChildId = 1;

  @override
  String? get lastSlotAvailabilityMessage => null;

  @override
  Future<List<AppointmentModel>> fetchAppointments(String userId) async =>
      _appointments.where((item) => item.userId == userId).toList();

  @override
  Stream<List<AppointmentModel>> watchAppointments(String userId) =>
      const Stream<List<AppointmentModel>>.empty();

  @override
  Future<List<AppointmentSlot>> getAvailableSlots(DateTime date) async {
    final key =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    return _slotsByDay[key] ?? const [];
  }

  @override
  Future<AppointmentModel> createAppointment(
    AppointmentModel appointment, {
    String? requestId,
  }) async {
    if (failCreateWith != null) throw failCreateWith!;
    lastRequestId = requestId;
    final created = appointment.copyWith(
      id: 'child-${_nextChildId++}',
      status: AppointmentStatus.requested.value,
      updatedAt: DateTime.utc(2026, 12, 3, 2),
    );
    createdAppointments.add(created);
    return created;
  }

  @override
  Future<void> changeAgreement({
    required AppointmentModel appointment,
    required String action,
    required String requestId,
    String? reason,
  }) async {}

  @override
  Future<void> rescheduleAppointment({
    required String appointmentId,
    required DateTime expectedScheduledAt,
    required int expectedScheduleRevision,
    int expectedProposalRevision = 0,
    required DateTime scheduledAt,
    required String requestId,
  }) async {}
}

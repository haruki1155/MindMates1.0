import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/home/screens/home_appointment_calendar_screen.dart';
import 'package:mind_mates/features/sleep/models/sleep_goals.dart';
import 'package:mind_mates/features/sleep/models/sleep_models.dart';
import 'package:mind_mates/models/appointment_model.dart';
import 'package:mind_mates/models/user_model.dart';
import 'package:mind_mates/providers/appointment_provider.dart';
import 'package:mind_mates/providers/sleep_provider.dart';
import 'package:mind_mates/providers/user_provider.dart';
import 'package:mind_mates/repositories/appointment_repository.dart';
import 'package:mind_mates/repositories/sleep_repository.dart';
import 'package:mind_mates/repositories/user_repository.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('a logged night shows on the main calendar and its day card', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final entry = SleepQuickLog.build(
      userId: 'user_1',
      wakeDate: DateTime(2026, 4, 12),
      bedtimeMinute: 23 * 60,
      wakeMinute: 6 * 60 + 30,
      rating: 4,
      now: DateTime(2026, 4, 12, 8),
    )!;
    final appointments = AppointmentProvider(_Appointments());
    await appointments.loadAppointments('user_1');
    final sleep = SleepProvider(_Sleep([entry]));
    final users = UserProvider(UserRepository())
      ..setUser(const UserModel(id: 'user_1', email: 'user@example.com'));

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: users),
          ChangeNotifierProvider<AppointmentProvider>.value(
            value: appointments,
          ),
          ChangeNotifierProvider<SleepProvider>.value(value: sleep),
        ],
        child: MaterialApp(
          home: HomeAppointmentCalendarScreen(
            initialDate: DateTime(2026, 4, 12),
            nowProvider: () => DateTime(2026, 4, 10, 9),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('calendar-sleep-2026-4-12')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('calendar-sleep-2026-4-11')),
      findsNothing,
    );
    expect(find.text('Sleep'), findsOneWidget);
    expect(find.textContaining('7h 30m · Good'), findsOneWidget);
  });
}

class _Appointments extends AppointmentRepository {
  @override
  Future<List<AppointmentModel>> fetchAppointments(String userId) async =>
      const [];

  @override
  Stream<List<AppointmentModel>> watchAppointments(String userId) =>
      const Stream<List<AppointmentModel>>.empty();
}

class _Sleep extends SleepRepository {
  _Sleep(this.entries);

  final List<SleepEntry> entries;

  @override
  Future<SleepLoadResult> load(String userId) async => SleepLoadResult(
    entries: entries,
    consent: SleepConsent(
      choice: SleepConsentChoice.localOnly,
      version: SleepConsent.currentVersion,
      decidedAt: DateTime(2026),
    ),
    pendingSync: false,
  );
}

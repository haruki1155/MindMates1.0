import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/sleep/models/sleep_goals.dart';
import 'package:mind_mates/features/sleep/models/sleep_models.dart';
import 'package:mind_mates/features/sleep/screens/sleep_quality_screen.dart';
import 'package:mind_mates/features/sleep/widgets/sleep_trends_view.dart';
import 'package:mind_mates/providers/auth_provider.dart';
import 'package:mind_mates/providers/sleep_provider.dart';
import 'package:mind_mates/repositories/auth_repository.dart';
import 'package:mind_mates/repositories/sleep_repository.dart';
import 'package:mind_mates/services/auth/auth_service.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('the diary opens on Today and every tab renders', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _Sleep();
    final provider = SleepProvider(repository);
    await provider.load('user_1');

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: provider),
          ChangeNotifierProvider(create: (_) => AuthProvider(_Auth())),
        ],
        child: const MaterialApp(home: SleepQualityScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('How did you sleep last night?'), findsOneWidget);

    await tester.tap(find.text('Trends'));
    await tester.pumpAndSettle();
    expect(find.byType(SleepHoursChart), findsOneWidget);

    await tester.tap(find.text('Goals'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(repository.savedGoals?.targetSleepMinutes, 8 * 60);
    expect(find.text('8h'), findsOneWidget);

    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();
    expect(find.text('Log this night'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _Auth extends AuthRepository {
  _Auth() : super(AuthService());
  @override
  String? get currentUserId => 'user_1';
}

class _Sleep extends SleepRepository {
  SleepGoals? savedGoals;

  @override
  Future<SleepLoadResult> load(String userId) async => SleepLoadResult(
    entries: const [],
    consent: SleepConsent(
      choice: SleepConsentChoice.localOnly,
      version: SleepConsent.currentVersion,
      decidedAt: DateTime(2026),
    ),
    pendingSync: false,
    goals: savedGoals ?? SleepGoals.none,
  );

  @override
  Future<void> saveGoals(
    String userId,
    SleepGoals goals, {
    required bool cloudEnabled,
  }) async {
    savedGoals = goals;
  }
}

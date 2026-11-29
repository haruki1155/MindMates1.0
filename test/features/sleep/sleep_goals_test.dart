import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/sleep/models/sleep_goals.dart';
import 'package:mind_mates/features/sleep/models/sleep_models.dart';
import 'package:mind_mates/features/sleep/widgets/sleep_quick_log_card.dart';

/// A night ending on [wake] (a Manila wall-clock date) with the given times.
SleepEntry night(
  DateTime wakeDate, {
  required int bed,
  required int wake,
  int quality = 4,
  int? sleepiness = 2,
}) {
  return SleepQuickLog.build(
    userId: 'u1',
    wakeDate: wakeDate,
    bedtimeMinute: bed,
    wakeMinute: wake,
    rating: quality,
    now: DateTime(2026, 11, 29, 8),
  )!.copyWithSleepiness(sleepiness);
}

extension on SleepEntry {
  SleepEntry copyWithSleepiness(int? value) => SleepEntry(
    id: id,
    userId: userId,
    wakeDateKey: wakeDateKey,
    attemptedSleepAt: attemptedSleepAt,
    sleepOnsetAt: sleepOnsetAt,
    finalWakeAt: finalWakeAt,
    outOfBedAt: outOfBedAt,
    awakeningCount: awakeningCount,
    awakeMinutes: awakeMinutes,
    napCount: napCount,
    napMinutes: napMinutes,
    restfulness: restfulness,
    daytimeSleepiness: value,
    perceivedQuality: perceivedQuality,
    contributorTags: contributorTags,
    concernTags: concernTags,
    createdAt: createdAt,
    clientUpdatedAt: clientUpdatedAt,
  );
}

void main() {
  final today = DateTime(2026, 11, 29);
  // 08:00 Manila on Nov 29.
  final now = DateTime.utc(2026, 11, 29);

  test('clock offsets wrap around midnight', () {
    expect(SleepGoalCalculator.clockOffset(23 * 60 + 50, 10), -20);
    expect(SleepGoalCalculator.clockOffset(30, 23 * 60 + 30), 60);
    expect(SleepGoalCalculator.clockOffset(7 * 60, 7 * 60), 0);
  });

  test('a quick log builds a valid entry with no sleepiness rating', () {
    final entry = SleepQuickLog.build(
      userId: 'u1',
      wakeDate: today,
      bedtimeMinute: 23 * 60 + 30,
      wakeMinute: 6 * 60 + 45,
      rating: 5,
      now: now,
    )!;
    expect(entry.attemptedSleepAt, DateTime(2026, 11, 28, 23, 30));
    expect(entry.finalWakeAt, DateTime(2026, 11, 29, 6, 45));
    expect(SleepCalculator.measures(entry).totalSleepMinutes, 7 * 60 + 15);
    expect(entry.perceivedQuality, 5);
    expect(entry.restfulness, 5);
    expect(entry.daytimeSleepiness, isNull);
    expect(SleepCalculator.validate(entry, now: now), isNull);
  });

  test('bedtime goal: earlier is fine, 30 minutes late still counts', () {
    const goals = SleepGoals(targetBedtimeMinute: 23 * 60 + 30);
    bool met(int bed) => SleepGoalCalculator.evaluate(
      night(today, bed: bed, wake: 7 * 60),
      goals,
    ).bedtimeMet!;
    expect(met(22 * 60), isTrue);
    expect(met(0), isTrue); // 00:00 is 30 minutes after 23:30.
    expect(met(15), isFalse); // 00:15 is 45 minutes late.
  });

  test('wake goal counts 30 minutes either side; unset goals are null', () {
    const goals = SleepGoals(targetWakeMinute: 7 * 60);
    final early = SleepGoalCalculator.evaluate(
      night(today, bed: 23 * 60, wake: 6 * 60 + 30),
      goals,
    );
    final late = SleepGoalCalculator.evaluate(
      night(today, bed: 23 * 60, wake: 8 * 60),
      goals,
    );
    expect(early.wakeMet, isTrue);
    expect(late.wakeMet, isFalse);
    expect(early.sleepMet, isNull);
    expect(early.bedtimeMet, isNull);
  });

  test('weekly progress counts only nights in the window', () {
    const goals = SleepGoals(targetSleepMinutes: 7 * 60);
    final entries = [
      night(today, bed: 23 * 60, wake: 7 * 60), // 8h
      night(
        today.subtract(const Duration(days: 1)),
        bed: 1 * 60,
        wake: 7 * 60,
      ), // 6h
      night(
        today.subtract(const Duration(days: 10)),
        bed: 22 * 60,
        wake: 7 * 60,
      ), // outside
    ];
    final progress = SleepGoalCalculator.progress(entries, goals, now: now);
    expect(progress.sleep.met, 1);
    expect(progress.sleep.logged, 2);
    expect(progress.bedtime.logged, 0);
  });

  test('usual times average bedtimes across midnight', () {
    final entries = [
      night(today, bed: 23 * 60 + 30, wake: 7 * 60),
      night(
        today.subtract(const Duration(days: 1)),
        bed: 30,
        wake: 7 * 60 + 30,
      ),
    ];
    final usual = SleepGoalCalculator.usualTimes(entries);
    expect(usual.bedtime, 0);
    expect(usual.wake, 7 * 60 + 15);
    expect(SleepGoalCalculator.usualTimes(const []), (
      bedtime: 23 * 60,
      wake: 7 * 60,
    ));
  });

  test('goals drop out-of-range values when loaded', () {
    final goals = SleepGoals.fromJson({
      'targetSleepMinutes': 60,
      'targetBedtimeMinute': 1410,
      'targetWakeMinute': 'seven',
    });
    expect(goals.targetSleepMinutes, isNull);
    expect(goals.targetBedtimeMinute, 1410);
    expect(goals.targetWakeMinute, isNull);
    expect(SleepGoals.fromJson(goals.toJson()), goals);
  });

  test(
    'a missing sleepiness rating survives JSON and is skipped in averages',
    () {
      final quick = night(today, bed: 23 * 60, wake: 7 * 60, sleepiness: null);
      final rated = night(
        today.subtract(const Duration(days: 1)),
        bed: 23 * 60,
        wake: 7 * 60,
        sleepiness: 4,
      );
      expect(SleepEntry.fromJson(quick.toJson()).daytimeSleepiness, isNull);
      final summary = SleepCalculator.summarize(
        [quick, rated],
        days: 7,
        now: now,
      );
      expect(summary.averageSleepiness, 4);
      expect(
        SleepCalculator.summarize([quick], days: 7, now: now).averageSleepiness,
        isNull,
      );
    },
  );

  testWidgets('the quick log saves in three taps', (tester) async {
    SleepEntry? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SleepQuickLogCard(
              userId: 'u1',
              entries: const [],
              saving: false,
              now: now,
              onSave: (entry) async {
                saved = entry;
                return true;
              },
              onDetails: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('11:00 PM'), findsOneWidget);
    expect(find.text('7:00 AM'), findsOneWidget);
    expect(find.text('8h asleep'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tester.tap(find.text('Good'));
    await tester.pump();
    await tester.tap(save);
    await tester.pump();

    expect(saved?.perceivedQuality, 4);
    expect(saved?.wakeDateKey, '20261129');
    expect(find.textContaining('Sleep logged'), findsOneWidget);
  });

  testWidgets('a night already logged shows its summary instead', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SleepQuickLogCard(
            userId: 'u1',
            entries: [night(today, bed: 23 * 60, wake: 6 * 60, quality: 5)],
            saving: false,
            now: now,
            onSave: (_) async => true,
            onDetails: (_) {},
          ),
        ),
      ),
    );
    expect(find.text("Last night's sleep is logged"), findsOneWidget);
    expect(find.textContaining('7h · Great'), findsOneWidget);
  });
}

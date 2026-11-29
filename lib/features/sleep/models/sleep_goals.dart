import 'sleep_models.dart';

/// Personal sleep targets. Each one is optional; null means "not set".
/// Clock targets are minutes after midnight (Asia/Manila wall clock).
class SleepGoals {
  const SleepGoals({
    this.targetSleepMinutes,
    this.targetBedtimeMinute,
    this.targetWakeMinute,
  });

  static const none = SleepGoals();

  /// A bedtime or wake time within this many minutes counts as on target.
  static const toleranceMinutes = 30;
  static const minSleepMinutes = 180;
  static const maxSleepMinutes = 900;

  final int? targetSleepMinutes;
  final int? targetBedtimeMinute;
  final int? targetWakeMinute;

  bool get isEmpty =>
      targetSleepMinutes == null &&
      targetBedtimeMinute == null &&
      targetWakeMinute == null;

  Map<String, dynamic> toJson() => {
    'targetSleepMinutes': targetSleepMinutes,
    'targetBedtimeMinute': targetBedtimeMinute,
    'targetWakeMinute': targetWakeMinute,
  };

  /// Drops any value outside its valid range instead of failing the load.
  factory SleepGoals.fromJson(Map<String, dynamic>? json) {
    if (json == null) return none;
    int? within(Object? value, int min, int max) =>
        value is int && value >= min && value <= max ? value : null;
    return SleepGoals(
      targetSleepMinutes: within(
        json['targetSleepMinutes'],
        minSleepMinutes,
        maxSleepMinutes,
      ),
      targetBedtimeMinute: within(json['targetBedtimeMinute'], 0, 1439),
      targetWakeMinute: within(json['targetWakeMinute'], 0, 1439),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SleepGoals &&
      other.targetSleepMinutes == targetSleepMinutes &&
      other.targetBedtimeMinute == targetBedtimeMinute &&
      other.targetWakeMinute == targetWakeMinute;

  @override
  int get hashCode =>
      Object.hash(targetSleepMinutes, targetBedtimeMinute, targetWakeMinute);
}

/// Whether one night met each goal; null when that goal is not set.
class SleepGoalResult {
  const SleepGoalResult({this.sleepMet, this.bedtimeMet, this.wakeMet});

  final bool? sleepMet;
  final bool? bedtimeMet;
  final bool? wakeMet;
}

/// Nights that met a goal out of the nights logged in the window.
class SleepGoalTally {
  const SleepGoalTally({required this.met, required this.logged});

  final int met;
  final int logged;

  double get ratio => logged == 0 ? 0 : met / logged;
}

class SleepGoalProgress {
  const SleepGoalProgress({
    required this.sleep,
    required this.bedtime,
    required this.wake,
  });

  final SleepGoalTally sleep;
  final SleepGoalTally bedtime;
  final SleepGoalTally wake;
}

class SleepGoalCalculator {
  const SleepGoalCalculator._();

  static int minuteOfDay(DateTime value) => value.hour * 60 + value.minute;

  /// Signed minutes from [target] to [actual] on a 24-hour clock, in
  /// [-720, 720). 23:50 vs a 00:10 target is -20, not +1420.
  static int clockOffset(int actual, int target) {
    final difference = (actual - target) % 1440;
    return difference >= 720 ? difference - 1440 : difference;
  }

  static SleepGoalResult evaluate(SleepEntry entry, SleepGoals goals) {
    final sleepTarget = goals.targetSleepMinutes;
    final bedtimeTarget = goals.targetBedtimeMinute;
    final wakeTarget = goals.targetWakeMinute;
    return SleepGoalResult(
      sleepMet: sleepTarget == null
          ? null
          : SleepCalculator.measures(entry).totalSleepMinutes >= sleepTarget,
      // "In bed by": earlier is fine, up to 30 minutes late still counts.
      bedtimeMet: bedtimeTarget == null
          ? null
          : clockOffset(minuteOfDay(entry.attemptedSleepAt), bedtimeTarget) <=
                SleepGoals.toleranceMinutes,
      // A regular wake time: within 30 minutes either side.
      wakeMet: wakeTarget == null
          ? null
          : clockOffset(minuteOfDay(entry.finalWakeAt), wakeTarget).abs() <=
                SleepGoals.toleranceMinutes,
    );
  }

  /// Progress over the [days] wake dates ending today.
  static SleepGoalProgress progress(
    List<SleepEntry> entries,
    SleepGoals goals, {
    int days = 7,
    DateTime? now,
  }) {
    final end = SleepCalculator.manilaDate(now ?? DateTime.now());
    final start = end.subtract(Duration(days: days - 1));
    final results = [
      for (final entry in entries)
        if (_inWindow(entry, start, end)) evaluate(entry, goals),
    ];
    SleepGoalTally tally(bool? Function(SleepGoalResult) pick) {
      final values = results.map(pick).nonNulls;
      return SleepGoalTally(
        met: values.where((met) => met).length,
        logged: values.length,
      );
    }

    return SleepGoalProgress(
      sleep: tally((result) => result.sleepMet),
      bedtime: tally((result) => result.bedtimeMet),
      wake: tally((result) => result.wakeMet),
    );
  }

  static bool _inWindow(SleepEntry entry, DateTime start, DateTime end) {
    final date = SleepEntry.dateFromWakeKey(entry.wakeDateKey);
    return !date.isBefore(start) && !date.isAfter(end);
  }

  /// Average bedtime and wake time of the latest seven entries, so the quick
  /// log starts from the student's own routine. Falls back to 23:00 / 07:00.
  static ({int bedtime, int wake}) usualTimes(List<SleepEntry> entries) {
    final recent = [...entries]
      ..sort((a, b) => b.wakeDateKey.compareTo(a.wakeDateKey));
    final sample = recent.take(7).toList();
    if (sample.isEmpty) return (bedtime: 23 * 60, wake: 7 * 60);
    // Shift evening bedtimes past midnight so 23:30 and 00:30 average to 00:00.
    int nightMinute(DateTime value) {
      final minute = minuteOfDay(value);
      return minute < 12 * 60 ? minute + 1440 : minute;
    }

    int average(Iterable<int> values) =>
        (values.reduce((a, b) => a + b) / values.length).round();
    final bedtime =
        average(sample.map((entry) => nightMinute(entry.attemptedSleepAt))) %
        1440;
    final wake = average(sample.map((entry) => minuteOfDay(entry.finalWakeAt)));
    // Round to 5 minutes so the pickers show tidy times.
    int tidy(int minute) => ((minute / 5).round() * 5) % 1440;
    return (bedtime: tidy(bedtime), wake: tidy(wake));
  }
}

/// Builds the entry for a 3-tap quick log: bedtime, wake time and one rating.
class SleepQuickLog {
  const SleepQuickLog._();

  /// Returns null when the two times cannot form a night of 24 hours or less.
  static SleepEntry? build({
    required String userId,
    required DateTime wakeDate,
    required int bedtimeMinute,
    required int wakeMinute,
    required int rating,
    SleepEntry? existing,
    DateTime? now,
  }) {
    final times = SleepCalculator.composeTimes(
      wakeDate: wakeDate,
      attemptedMinutes: bedtimeMinute,
      onsetMinutes: bedtimeMinute,
      finalWakeMinutes: wakeMinute,
      outOfBedMinutes: wakeMinute,
    );
    if (times == null) return null;
    final timestamp = now ?? DateTime.now();
    return SleepEntry(
      id: SleepEntry.documentId(userId, wakeDate),
      userId: userId,
      wakeDateKey: SleepEntry.wakeKey(wakeDate),
      attemptedSleepAt: times[0],
      sleepOnsetAt: times[1],
      finalWakeAt: times[2],
      outOfBedAt: times[3],
      awakeningCount: 0,
      awakeMinutes: 0,
      napCount: 0,
      napMinutes: 0,
      // One question covers both: how well did you sleep / feel rested.
      restfulness: rating,
      daytimeSleepiness: null,
      perceivedQuality: rating,
      contributorTags: existing?.contributorTags ?? const {},
      concernTags: existing?.concernTags ?? const {},
      createdAt: existing?.createdAt ?? timestamp,
      clientUpdatedAt: timestamp,
    );
  }
}

String formatClockMinute(int minute) {
  final hour24 = minute ~/ 60;
  final hour = hour24 % 12 == 0 ? 12 : hour24 % 12;
  final suffix = hour24 < 12 ? 'AM' : 'PM';
  return '$hour:${(minute % 60).toString().padLeft(2, '0')} $suffix';
}

String formatSleepDuration(int minutes) {
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '${hours}h' : '${hours}h ${rest}m';
}

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/sleep_goals.dart';
import '../models/sleep_models.dart';
import 'sleep_widgets.dart';

/// Nights in the window, oldest first; null where nothing was logged.
List<(DateTime, SleepEntry?)> sleepNights(
  List<SleepEntry> entries, {
  required int days,
  DateTime? now,
}) {
  final end = SleepCalculator.manilaDate(now ?? DateTime.now());
  final byKey = {for (final entry in entries) entry.wakeDateKey: entry};
  return [
    for (var offset = days - 1; offset >= 0; offset--)
      () {
        final date = end.subtract(Duration(days: offset));
        return (date, byKey[SleepEntry.wakeKey(date)]);
      }(),
  ];
}

class SleepTrendsView extends StatefulWidget {
  const SleepTrendsView({
    super.key,
    required this.entries,
    required this.goals,
    required this.summaryFor,
    required this.progressFor,
    required this.observations,
    this.now,
  });

  final List<SleepEntry> entries;
  final SleepGoals goals;
  final SleepWindowSummary Function(int days) summaryFor;
  final SleepGoalProgress Function(int days) progressFor;
  final List<SleepContributorObservation> observations;
  final DateTime? now;

  @override
  State<SleepTrendsView> createState() => _SleepTrendsViewState();
}

class _SleepTrendsViewState extends State<SleepTrendsView> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final summary = widget.summaryFor(_days);
    final progress = widget.progressFor(_days);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 7, label: Text('7 days')),
            ButtonSegment(value: 30, label: Text('30 days')),
          ],
          selected: {_days},
          onSelectionChanged: (value) => setState(() => _days = value.first),
        ),
        const SizedBox(height: 14),
        SleepCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Hours slept', style: SleepText.section),
              const SizedBox(height: 4),
              const Text(
                'Bar color shows how well you slept.',
                style: TextStyle(color: SleepPalette.muted, fontSize: 12),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 200,
                child: SleepHoursChart(
                  nights: sleepNights(
                    widget.entries,
                    days: _days,
                    now: widget.now,
                  ),
                  goalMinutes: widget.goals.targetSleepMinutes,
                ),
              ),
            ],
          ),
        ),
        if (!widget.goals.isEmpty) ...[
          const SizedBox(height: 14),
          _GoalHitRates(goals: widget.goals, progress: progress),
        ],
        const SizedBox(height: 14),
        SleepSummaryGrid(summary: summary),
        if (summary.entryCount < 3) ...[
          const SizedBox(height: 10),
          const SleepMessageCard(
            message:
                'Not enough data yet for schedule regularity or contributor patterns. Add at least three entries.',
          ),
        ],
        if (widget.observations.isNotEmpty) ...[
          const SizedBox(height: 22),
          const Text('Possible patterns', style: SleepText.section),
          const SizedBox(height: 8),
          for (final observation in widget.observations)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SleepMessageCard(message: observation.message),
            ),
        ],
        const SizedBox(height: 14),
        const SleepMessageCard(
          message:
              'For general wellness only — estimates and patterns are not a diagnosis or medical score.',
        ),
      ],
    );
  }
}

class SleepHoursChart extends StatelessWidget {
  const SleepHoursChart({
    super.key,
    required this.nights,
    required this.goalMinutes,
  });

  final List<(DateTime, SleepEntry?)> nights;
  final int? goalMinutes;

  @override
  Widget build(BuildContext context) {
    const weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final wide = nights.length <= 7;
    final goalHours = goalMinutes == null ? null : goalMinutes! / 60;
    return BarChart(
      BarChartData(
        minY: 0,
        maxY: 12,
        alignment: BarChartAlignment.spaceAround,
        borderData: FlBorderData(show: false),
        gridData: const FlGridData(
          drawVerticalLine: false,
          horizontalInterval: 3,
        ),
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            if (goalHours != null)
              HorizontalLine(
                y: goalHours,
                color: SleepPalette.night,
                strokeWidth: 1.5,
                dashArray: const [6, 4],
                label: HorizontalLineLabel(
                  show: true,
                  alignment: Alignment.topRight,
                  style: const TextStyle(
                    color: SleepPalette.night,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                  labelResolver: (_) => 'Goal',
                ),
              ),
          ],
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              interval: 3,
              getTitlesWidget: (value, meta) => SideTitleWidget(
                meta: meta,
                child: Text(
                  '${value.toInt()}h',
                  softWrap: false,
                  style: const TextStyle(fontSize: 10),
                ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              getTitlesWidget: (value, meta) {
                final index = value.toInt();
                if (index < 0 || index >= nights.length) {
                  return const SizedBox.shrink();
                }
                final date = nights[index].$1;
                // 30 days: label every fifth day so the axis stays readable.
                if (!wide && index % 5 != 0) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    wide ? weekdays[date.weekday - 1] : '${date.day}',
                    style: const TextStyle(fontSize: 10),
                  ),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => SleepPalette.ink,
            getTooltipItem: (group, _, rod, _) {
              final night = nights[group.x];
              final entry = night.$2;
              return BarTooltipItem(
                entry == null
                    ? '${sleepDateLabel(night.$1)}\nNot logged'
                    : '${sleepDateLabel(night.$1)}\n'
                          '${formatSleepDuration(SleepCalculator.measures(entry).totalSleepMinutes)}'
                          ' · ${sleepQualityFaces[(entry.perceivedQuality - 1).clamp(0, 4)].$2}',
                const TextStyle(color: Colors.white, fontSize: 11),
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < nights.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: nights[i].$2 == null
                      ? 0
                      : (SleepCalculator.measures(
                                  nights[i].$2!,
                                ).totalSleepMinutes /
                                60)
                            .clamp(0, 12)
                            .toDouble(),
                  color: nights[i].$2 == null
                      ? Colors.transparent
                      : sleepQualityColor(nights[i].$2!.perceivedQuality),
                  width: wide ? 18 : 6,
                  borderRadius: BorderRadius.circular(4),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _GoalHitRates extends StatelessWidget {
  const _GoalHitRates({required this.goals, required this.progress});

  final SleepGoals goals;
  final SleepGoalProgress progress;

  @override
  Widget build(BuildContext context) {
    final rows = [
      if (goals.targetSleepMinutes != null)
        (
          'Slept ${formatSleepDuration(goals.targetSleepMinutes!)}+',
          progress.sleep,
        ),
      if (goals.targetBedtimeMinute != null)
        (
          'In bed by ${formatClockMinute(goals.targetBedtimeMinute!)}',
          progress.bedtime,
        ),
      if (goals.targetWakeMinute != null)
        (
          'Woke near ${formatClockMinute(goals.targetWakeMinute!)}',
          progress.wake,
        ),
    ];
    return SleepCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Goals hit', style: SleepText.section),
          const SizedBox(height: 8),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(child: Text(row.$1)),
                  Text(
                    row.$2.logged == 0
                        ? 'No nights yet'
                        : '${row.$2.met} of ${row.$2.logged} nights',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class SleepSummaryGrid extends StatelessWidget {
  const SleepSummaryGrid({super.key, required this.summary});
  final SleepWindowSummary summary;
  @override
  Widget build(BuildContext context) {
    String duration(double? minutes) =>
        minutes == null ? '--' : '${(minutes / 60).toStringAsFixed(1)} h';
    String rating(double? value) =>
        value == null ? '--/5' : '${value.toStringAsFixed(1)}/5';
    final cards = [
      ('Entries', '${summary.entryCount}', Icons.nights_stay_outlined),
      (
        'Estimated sleep',
        duration(summary.averageSleepMinutes),
        Icons.bedtime_outlined,
      ),
      ('Quality', rating(summary.averageQuality), Icons.star_outline),
      (
        'Restfulness',
        rating(summary.averageRestfulness),
        Icons.wb_sunny_outlined,
      ),
      (
        'Efficiency',
        summary.averageEfficiency == null
            ? '--'
            : '${summary.averageEfficiency!.toStringAsFixed(0)}%',
        Icons.speed_outlined,
      ),
      (
        'Daytime sleepiness',
        rating(summary.averageSleepiness),
        Icons.battery_2_bar_outlined,
      ),
      (
        'Schedule shift',
        summary.averageScheduleShiftMinutes == null
            ? 'Not enough data'
            : '${summary.averageScheduleShiftMinutes!.round()} min',
        Icons.schedule_outlined,
      ),
      (
        'Night wakefulness',
        summary.averageWakefulnessMinutes == null
            ? '--'
            : '${summary.averageWakefulnessMinutes!.round()} min',
        Icons.visibility_outlined,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final item in cards)
              SizedBox(
                width: width,
                child: SleepCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(item.$3, size: 21, color: SleepPalette.teal),
                      const SizedBox(height: 8),
                      Text(
                        item.$2,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        item.$1,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

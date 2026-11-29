import 'package:flutter/material.dart';

import '../models/sleep_goals.dart';
import 'sleep_widgets.dart';

/// Hours, bedtime and wake-time goals, each with this week's progress.
class SleepGoalsView extends StatelessWidget {
  const SleepGoalsView({
    super.key,
    required this.goals,
    required this.progress,
    required this.onChanged,
  });

  final SleepGoals goals;
  final SleepGoalProgress progress;
  final ValueChanged<SleepGoals> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        const Text(
          'Small, steady targets work best. A bedtime or wake time within 30 minutes counts.',
          style: TextStyle(color: SleepPalette.muted),
        ),
        const SizedBox(height: 14),
        _GoalTile(
          icon: Icons.hourglass_bottom_rounded,
          title: 'Hours per night',
          valueLabel: goals.targetSleepMinutes == null
              ? null
              : formatSleepDuration(goals.targetSleepMinutes!),
          tally: progress.sleep,
          onEnable: () => onChanged(_with(sleep: 8 * 60)),
          onDisable: () => onChanged(_with(clearSleep: true)),
          onEdit: () => _pickHours(context),
        ),
        _GoalTile(
          icon: Icons.bedtime_outlined,
          title: 'In bed by',
          valueLabel: goals.targetBedtimeMinute == null
              ? null
              : formatClockMinute(goals.targetBedtimeMinute!),
          tally: progress.bedtime,
          onEnable: () => onChanged(_with(bedtime: 23 * 60)),
          onDisable: () => onChanged(_with(clearBedtime: true)),
          onEdit: () => _pickClock(context, bedtime: true),
        ),
        _GoalTile(
          icon: Icons.wb_twilight_rounded,
          title: 'Wake up at',
          valueLabel: goals.targetWakeMinute == null
              ? null
              : formatClockMinute(goals.targetWakeMinute!),
          tally: progress.wake,
          onEnable: () => onChanged(_with(wake: 7 * 60)),
          onDisable: () => onChanged(_with(clearWake: true)),
          onEdit: () => _pickClock(context, bedtime: false),
        ),
        const SizedBox(height: 8),
        const SleepMessageCard(
          message:
              'Most students feel best with 7–9 hours. Waking at the same time every day, even on weekends, is one of the most helpful habits.',
        ),
      ],
    );
  }

  SleepGoals _with({
    int? sleep,
    int? bedtime,
    int? wake,
    bool clearSleep = false,
    bool clearBedtime = false,
    bool clearWake = false,
  }) => SleepGoals(
    targetSleepMinutes: clearSleep ? null : sleep ?? goals.targetSleepMinutes,
    targetBedtimeMinute: clearBedtime
        ? null
        : bedtime ?? goals.targetBedtimeMinute,
    targetWakeMinute: clearWake ? null : wake ?? goals.targetWakeMinute,
  );

  Future<void> _pickHours(BuildContext context) async {
    final options = [
      for (var minutes = 6 * 60; minutes <= 10 * 60; minutes += 30) minutes,
    ];
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text(
                'Hours per night',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            for (final minutes in options)
              ListTile(
                title: Text(formatSleepDuration(minutes)),
                trailing: minutes == goals.targetSleepMinutes
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(sheetContext, minutes),
              ),
          ],
        ),
      ),
    );
    if (picked != null) onChanged(_with(sleep: picked));
  }

  Future<void> _pickClock(BuildContext context, {required bool bedtime}) async {
    final current =
        (bedtime ? goals.targetBedtimeMinute : goals.targetWakeMinute) ??
        (bedtime ? 23 * 60 : 7 * 60);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked == null) return;
    final minute = picked.hour * 60 + picked.minute;
    onChanged(bedtime ? _with(bedtime: minute) : _with(wake: minute));
  }
}

class _GoalTile extends StatelessWidget {
  const _GoalTile({
    required this.icon,
    required this.title,
    required this.valueLabel,
    required this.tally,
    required this.onEnable,
    required this.onDisable,
    required this.onEdit,
  });

  final IconData icon;
  final String title;
  final String? valueLabel;
  final SleepGoalTally tally;
  final VoidCallback onEnable;
  final VoidCallback onDisable;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final enabled = valueLabel != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SleepCard(
        child: Row(
          children: [
            SizedBox.square(
              dimension: 56,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: enabled ? tally.met / 7 : 0,
                    strokeWidth: 6,
                    backgroundColor: const Color(0xFFEDE7D6),
                    color: SleepPalette.teal,
                  ),
                  Icon(icon, color: SleepPalette.teal),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  if (enabled) ...[
                    InkWell(
                      onTap: onEdit,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              valueLabel!,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: SleepPalette.ink,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.edit_outlined, size: 16),
                          ],
                        ),
                      ),
                    ),
                    Text(
                      '${tally.met} of 7 nights this week',
                      style: const TextStyle(color: SleepPalette.muted),
                    ),
                  ] else
                    const Text(
                      'Not set',
                      style: TextStyle(color: SleepPalette.muted),
                    ),
                ],
              ),
            ),
            Switch(
              value: enabled,
              activeThumbColor: SleepPalette.teal,
              onChanged: (value) => value ? onEnable() : onDisable(),
            ),
          ],
        ),
      ),
    );
  }
}

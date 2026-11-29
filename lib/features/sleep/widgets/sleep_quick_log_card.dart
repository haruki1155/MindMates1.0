import 'package:flutter/material.dart';

import '../models/sleep_goals.dart';
import '../models/sleep_models.dart';
import 'sleep_widgets.dart';

/// Three taps: bedtime, wake time (both pre-filled from the student's usual
/// routine) and one face. "Add details" opens the full diary form.
class SleepQuickLogCard extends StatefulWidget {
  const SleepQuickLogCard({
    super.key,
    required this.userId,
    required this.entries,
    required this.saving,
    required this.onSave,
    required this.onDetails,
    this.now,
  });

  final String userId;
  final List<SleepEntry> entries;
  final bool saving;
  final Future<bool> Function(SleepEntry entry) onSave;

  /// Opens the full form, for today's entry when one exists.
  final ValueChanged<SleepEntry?> onDetails;
  final DateTime? now;

  @override
  State<SleepQuickLogCard> createState() => _SleepQuickLogCardState();
}

class _SleepQuickLogCardState extends State<SleepQuickLogCard> {
  late int _bedtime;
  late int _wake;
  int? _rating;

  DateTime get _today =>
      SleepCalculator.manilaDate(widget.now ?? DateTime.now());

  SleepEntry? get _todayEntry {
    final key = SleepEntry.wakeKey(_today);
    for (final entry in widget.entries) {
      if (entry.wakeDateKey == key) return entry;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final usual = SleepGoalCalculator.usualTimes(widget.entries);
    _bedtime = usual.bedtime;
    _wake = usual.wake;
  }

  SleepEntry? _draft(int rating) => SleepQuickLog.build(
    userId: widget.userId,
    wakeDate: _today,
    bedtimeMinute: _bedtime,
    wakeMinute: _wake,
    rating: rating,
    now: widget.now,
  );

  @override
  Widget build(BuildContext context) {
    final logged = _todayEntry;
    if (logged != null) {
      return _LoggedCard(entry: logged, onEdit: widget.onDetails);
    }

    final preview = _draft(_rating ?? 3);
    final minutes = preview == null
        ? null
        : SleepCalculator.measures(preview).totalSleepMinutes;
    return SleepCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('How did you sleep last night?', style: SleepText.section),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _TimeButton(
                  icon: Icons.bedtime_outlined,
                  label: 'Bed',
                  minute: _bedtime,
                  onPick: (value) => setState(() => _bedtime = value),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _TimeButton(
                  icon: Icons.wb_twilight_rounded,
                  label: 'Wake',
                  minute: _wake,
                  onPick: (value) => setState(() => _wake = value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              minutes == null
                  ? 'Check these times'
                  : '${formatSleepDuration(minutes)} asleep',
              style: const TextStyle(
                color: SleepPalette.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < sleepQualityFaces.length; i++)
                _FaceButton(
                  icon: sleepQualityFaces[i].$1,
                  label: sleepQualityFaces[i].$2,
                  color: sleepQualityColor(i + 1),
                  selected: _rating == i + 1,
                  onTap: () => setState(() => _rating = i + 1),
                ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _rating == null || preview == null || widget.saving
                ? null
                : _save,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: SleepPalette.teal,
            ),
            child: widget.saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Save'),
          ),
          Center(
            child: TextButton.icon(
              onPressed: () => widget.onDetails(null),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add details (awakenings, naps, tags)'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final entry = _draft(_rating!);
    if (entry == null) return;
    final saved = await widget.onSave(entry);
    if (saved && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sleep logged. Nice work keeping track.')),
      );
    }
  }
}

class _LoggedCard extends StatelessWidget {
  const _LoggedCard({required this.entry, required this.onEdit});

  final SleepEntry entry;
  final ValueChanged<SleepEntry?> onEdit;

  @override
  Widget build(BuildContext context) {
    final minutes = SleepCalculator.measures(entry).totalSleepMinutes;
    final face = sleepQualityFaces[(entry.perceivedQuality - 1).clamp(0, 4)];
    return SleepCard(
      color: const Color(0xFFEAF5F1),
      child: Row(
        children: [
          Icon(
            face.$1,
            size: 40,
            color: sleepQualityColor(entry.perceivedQuality),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Last night's sleep is logged",
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  '${formatSleepDuration(minutes)} · ${face.$2} · '
                  '${formatClockMinute(SleepGoalCalculator.minuteOfDay(entry.attemptedSleepAt))}'
                  ' – ${formatClockMinute(SleepGoalCalculator.minuteOfDay(entry.finalWakeAt))}',
                ),
              ],
            ),
          ),
          TextButton(onPressed: () => onEdit(entry), child: const Text('Edit')),
        ],
      ),
    );
  }
}

class _TimeButton extends StatelessWidget {
  const _TimeButton({
    required this.icon,
    required this.label,
    required this.minute,
    required this.onPick,
  });

  final IconData icon;
  final String label;
  final int minute;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: () async {
        final picked = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
        );
        if (picked != null) onPick(picked.hour * 60 + picked.minute);
      },
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        foregroundColor: SleepPalette.ink,
      ),
      child: Column(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16),
              const SizedBox(width: 4),
              Text(label, style: const TextStyle(fontSize: 12)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            formatClockMinute(minute),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _FaceButton extends StatelessWidget {
  const _FaceButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Sleep quality: $label',
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: .18) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? color : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 34,
                color: selected ? color : SleepPalette.muted,
              ),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../models/sleep_goals.dart';
import '../models/sleep_models.dart';
import 'sleep_widgets.dart';

/// Month grid of logged nights, each dot colored by sleep quality.
class SleepCalendarView extends StatefulWidget {
  const SleepCalendarView({
    super.key,
    required this.entries,
    required this.onOpenEntry,
    required this.onLogDate,
    this.now,
  });

  final List<SleepEntry> entries;
  final ValueChanged<SleepEntry> onOpenEntry;
  final ValueChanged<DateTime> onLogDate;
  final DateTime? now;

  @override
  State<SleepCalendarView> createState() => _SleepCalendarViewState();
}

class _SleepCalendarViewState extends State<SleepCalendarView> {
  late DateTime _today;
  late DateTime _month;
  late DateTime _selected;

  @override
  void initState() {
    super.initState();
    _today = SleepCalculator.manilaDate(widget.now ?? DateTime.now());
    _month = DateTime(_today.year, _today.month);
    _selected = _today;
  }

  @override
  Widget build(BuildContext context) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final byKey = {
      for (final entry in widget.entries) entry.wakeDateKey: entry,
    };
    final leading = DateTime(_month.year, _month.month).weekday % 7;
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    final selectedEntry = byKey[SleepEntry.wakeKey(_selected)];
    final logged = [
      for (var day = 1; day <= days; day++)
        ?byKey[SleepEntry.wakeKey(DateTime(_month.year, _month.month, day))],
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        SleepCard(
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous month',
                    onPressed: () => setState(
                      () => _month = DateTime(_month.year, _month.month - 1),
                    ),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      '${months[_month.month - 1]} ${_month.year}',
                      textAlign: TextAlign.center,
                      style: SleepText.section,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    onPressed: () => setState(
                      () => _month = DateTime(_month.year, _month.month + 1),
                    ),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              Row(
                children: [
                  for (final day in ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'])
                    Expanded(
                      child: Center(
                        child: Text(
                          day,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: SleepPalette.muted,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisExtent:
                      48 * MediaQuery.textScalerOf(context).scale(1),
                ),
                itemCount: ((leading + days) / 7).ceil() * 7,
                itemBuilder: (_, index) {
                  final day = index - leading + 1;
                  if (day < 1 || day > days) return const SizedBox.shrink();
                  final date = DateTime(_month.year, _month.month, day);
                  final entry = byKey[SleepEntry.wakeKey(date)];
                  return _DayCell(
                    date: date,
                    entry: entry,
                    selected: DateUtils.isSameDay(date, _selected),
                    future: date.isAfter(_today),
                    onTap: () => setState(() => _selected = date),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '${logged.length} night${logged.length == 1 ? '' : 's'} logged this month',
          style: const TextStyle(color: SleepPalette.muted),
        ),
        const SizedBox(height: 10),
        _SelectedDay(
          date: _selected,
          entry: selectedEntry,
          canLog: !_selected.isAfter(_today),
          onOpen: widget.onOpenEntry,
          onLog: () => widget.onLogDate(_selected),
        ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.entry,
    required this.selected,
    required this.future,
    required this.onTap,
  });

  final DateTime date;
  final SleepEntry? entry;
  final bool selected;
  final bool future;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final entry = this.entry;
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${sleepDateLabel(date)}'
          '${entry == null ? '' : ', sleep logged, ${sleepQualityFaces[(entry.perceivedQuality - 1).clamp(0, 4)].$2}'}',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFFFF1BF) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: selected
                ? Border.all(color: SleepPalette.sun, width: 2)
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${date.day}',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: future ? SleepPalette.muted : SleepPalette.ink,
                ),
              ),
              const SizedBox(height: 3),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: entry == null
                      ? Colors.transparent
                      : sleepQualityColor(entry.perceivedQuality),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectedDay extends StatelessWidget {
  const _SelectedDay({
    required this.date,
    required this.entry,
    required this.canLog,
    required this.onOpen,
    required this.onLog,
  });

  final DateTime date;
  final SleepEntry? entry;
  final bool canLog;
  final ValueChanged<SleepEntry> onOpen;
  final VoidCallback onLog;

  @override
  Widget build(BuildContext context) {
    final entry = this.entry;
    if (entry == null) {
      return SleepCard(
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${sleepDateLabel(date)}\nNo sleep logged',
                style: const TextStyle(height: 1.4),
              ),
            ),
            if (canLog)
              FilledButton.tonal(
                onPressed: onLog,
                child: const Text('Log this night'),
              ),
          ],
        ),
      );
    }
    final minutes = SleepCalculator.measures(entry).totalSleepMinutes;
    final face = sleepQualityFaces[(entry.perceivedQuality - 1).clamp(0, 4)];
    return SleepCard(
      child: InkWell(
        onTap: () => onOpen(entry),
        child: Row(
          children: [
            Icon(
              face.$1,
              size: 36,
              color: sleepQualityColor(entry.perceivedQuality),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sleepDateLabel(date),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '${formatSleepDuration(minutes)} · ${face.$2} · '
                    '${formatClockMinute(SleepGoalCalculator.minuteOfDay(entry.attemptedSleepAt))}'
                    ' – ${formatClockMinute(SleepGoalCalculator.minuteOfDay(entry.finalWakeAt))}',
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }
}

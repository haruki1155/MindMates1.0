import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/appointment_model.dart';
import '../../../providers/appointment_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/sleep_provider.dart';
import '../../../providers/user_provider.dart';
import '../../../routes/route_names.dart';
import '../../counseling/screens/pacc_counseling_screen.dart';
import '../../counseling/widgets/appointment_details_sheet.dart';
import '../../sleep/models/sleep_goals.dart';
import '../../sleep/models/sleep_models.dart';
import '../../sleep/widgets/sleep_widgets.dart';
import '../widgets/home_dashboard_widgets.dart';

// Feature-local presentation tokens. Booking logic and app-wide theme stay unchanged.
class _CalendarV2Palette {
  const _CalendarV2Palette._();
  static const background = Color(0xFFF7F8F4);
  static const ink = Color(0xFF1D343C);
  static const muted = Color(0xFF73878E);
  static const border = Color(0xFFE5EAE5);
  static const gold = Color(0xFFF8BF3C);

  static BoxDecoration get panel => BoxDecoration(
    color: Colors.white,
    border: Border.all(color: border),
    borderRadius: BorderRadius.circular(18),
  );
}

class HomeAppointmentCalendarScreen extends StatefulWidget {
  const HomeAppointmentCalendarScreen({
    super.key,
    this.initialDate,
    DateTime Function()? nowProvider,
  }) : _nowProvider = nowProvider ?? DateTime.now;

  final DateTime? initialDate;
  final DateTime Function() _nowProvider;

  @override
  State<HomeAppointmentCalendarScreen> createState() =>
      _HomeAppointmentCalendarScreenState();
}

class _HomeAppointmentCalendarScreenState
    extends State<HomeAppointmentCalendarScreen> {
  late DateTime _selectedDate;
  late DateTime _visibleMonth;
  late bool _automaticFocusApplied;
  String? _loadedUserId;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateUtils.dateOnly(
      widget.initialDate ?? widget._nowProvider(),
    );
    _visibleMonth = DateTime(_selectedDate.year, _selectedDate.month);
    _automaticFocusApplied = widget.initialDate != null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final userId = _currentUserId();
    final provider = _readProvider<AppointmentProvider>();
    if (userId == null || provider == null || _loadedUserId == userId) return;
    _loadedUserId = userId;
    // Sleep entries are read from this device, so they show without cloud sync.
    final sleep = _readProvider<SleepProvider>();
    if (sleep != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) sleep.load(userId);
      });
    }
    if (provider.loadedUserId == userId) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) provider.loadAppointments(userId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = _watchProvider<AppointmentProvider>();
    final userId = _currentUserId();
    final appointments = userId == null
        ? const <AppointmentModel>[]
        : (provider?.appointments ?? const <AppointmentModel>[])
              .where((appointment) => appointment.userId == userId)
              .toList(growable: false);
    _applyAutomaticFocusWhenReady(
      appointments,
      isLoading: provider?.isLoading ?? false,
      isReady: userId != null && provider?.loadedUserId == userId,
    );
    final selectedAppointments =
        appointments
            .where(
              (item) => isSameAppointmentDate(item.scheduledAt, _selectedDate),
            )
            .toList()
          ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    final sleepByKey = <String, SleepEntry>{
      for (final entry
          in _watchProvider<SleepProvider>()?.entries ?? const <SleepEntry>[])
        entry.wakeDateKey: entry,
    };
    final selectedSleep = sleepByKey[SleepEntry.wakeKey(_selectedDate)];

    return Scaffold(
      backgroundColor: _CalendarV2Palette.background,
      appBar: AppBar(
        toolbarHeight: 100,
        title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('PACC COUNSELING', style: TextStyle(color: Color(0xFFA17720), fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w800)),
          SizedBox(height: 6),
          Text('Appointment Calendar', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _CalendarV2Palette.ink)),
        ]),
        backgroundColor: _CalendarV2Palette.background,
        foregroundColor: _CalendarV2Palette.ink,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
        children: [
          if (userId == null)
            const _CalendarMessage(
              icon: Icons.lock_outline,
              title: 'Sign in to view appointments',
              message:
                  'Your counseling schedule will appear here after you sign in.',
            )
          else ...[
            _MonthCalendar(
              visibleMonth: _visibleMonth,
              selectedDate: _selectedDate,
              appointments: appointments,
              sleepByKey: sleepByKey,
              onPrevious: () => setState(() {
                _visibleMonth = DateTime(
                  _visibleMonth.year,
                  _visibleMonth.month - 1,
                );
              }),
              onNext: () => setState(() {
                _visibleMonth = DateTime(
                  _visibleMonth.year,
                  _visibleMonth.month + 1,
                );
              }),
              onToday: _goToToday,
            ),
            const SizedBox(height: 18),
            if (provider?.isLoading == true && appointments.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (provider?.errorMessage != null && appointments.isEmpty)
              _CalendarMessage(
                icon: Icons.cloud_off_outlined,
                title: 'Unable to load appointments',
                message: 'Check your connection and try again.',
                actionLabel: 'Retry',
                onAction: () => provider?.loadAppointments(userId),
              )
            else ...[
              if (provider?.errorMessage != null)
                _CachedWarning(
                  onRetry: () => provider?.loadAppointments(userId),
                ),
              _SelectedDayAgenda(
                date: _selectedDate,
                appointments: selectedAppointments,
                onAppointmentTap: (item) =>
                    showAppointmentDetailsSheet(context, item),
                onBook: _openBooking,
              ),
            ],
            if (selectedSleep != null) ...[
              const SizedBox(height: 14),
              _SleepDayCard(
                entry: selectedSleep,
                onOpen: () =>
                    Navigator.pushNamed(context, RouteNames.sleepQuality),
              ),
            ],
          ],
        ],
      ),
    );
  }

  void _goToToday() {
    final today = DateUtils.dateOnly(widget._nowProvider());
    setState(() {
      _visibleMonth = DateTime(today.year, today.month);
    });
  }

  void _applyAutomaticFocusWhenReady(
    List<AppointmentModel> appointments, {
    required bool isLoading,
    required bool isReady,
  }) {
    if (_automaticFocusApplied || isLoading || !isReady) return;
    _automaticFocusApplied = true;
    final focus = nextActiveAppointment(
      appointments,
      now: widget._nowProvider(),
    );
    if (focus == null) return;
    final date = DateUtils.dateOnly(focus.scheduledAt);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _selectedDate = date;
        _visibleMonth = DateTime(date.year, date.month);
      });
    });
  }

  void _openBooking() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const PaccCounselingScreen(startBooking: true),
      ),
    );
  }

  String? _currentUserId() {
    final auth = _readProvider<AuthProvider>();
    final authId = auth?.userId ?? auth?.hydrateCurrentUser();
    if (authId != null && authId.isNotEmpty) return authId;
    final profileId = _readProvider<UserProvider>()?.user?.id;
    return profileId == null || profileId.isEmpty ? null : profileId;
  }

  T? _readProvider<T>() {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  T? _watchProvider<T>() {
    try {
      return context.watch<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }
}

class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.visibleMonth,
    required this.selectedDate,
    required this.appointments,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
    this.sleepByKey = const {},
  });

  final DateTime visibleMonth;
  final DateTime selectedDate;
  final List<AppointmentModel> appointments;
  final Map<String, SleepEntry> sleepByKey;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;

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
    final first = DateTime(visibleMonth.year, visibleMonth.month);
    final leading = first.weekday % 7;
    final days = DateUtils.getDaysInMonth(
      visibleMonth.year,
      visibleMonth.month,
    );
    final cells = leading + days;
    final rows = (cells / 7).ceil();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _CalendarV2Palette.panel,
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                onPressed: onPrevious,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  '${months[visibleMonth.month - 1]} ${visibleMonth.year}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _CalendarV2Palette.ink,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: onNext,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onToday,
              style: TextButton.styleFrom(
                foregroundColor: _CalendarV2Palette.ink,
                minimumSize: const Size(64, 48),
              ),
              child: const Text('Today'),
            ),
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
                        color: _CalendarV2Palette.muted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 7),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 54 * MediaQuery.textScalerOf(context).scale(1),
            ),
            itemCount: rows * 7,
            itemBuilder: (_, index) {
              final day = index - leading + 1;
              if (day < 1 || day > days) return const SizedBox.shrink();
              final date = DateTime(visibleMonth.year, visibleMonth.month, day);
              final dayAppointments = appointments
                  .where(
                    (item) => isSameAppointmentDate(item.scheduledAt, date),
                  )
                  .toList();
              return _CalendarDay(
                date: date,
                selected: isSameAppointmentDate(date, selectedDate),
                appointments: dayAppointments,
                sleep: sleepByKey[SleepEntry.wakeKey(date)],
              );
            },
          ),
          if (appointments.isNotEmpty) ...[
            const SizedBox(height: 12),
            _StatusLegend(appointments: appointments),
          ],
          if (sleepByKey.isNotEmpty) ...[
            const SizedBox(height: 6),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.bedtime_rounded, size: 12, color: _CalendarV2Palette.muted),
                SizedBox(width: 4),
                Text(
                  'Sleep logged',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _CalendarV2Palette.muted,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CalendarDay extends StatelessWidget {
  const _CalendarDay({
    required this.date,
    required this.selected,
    required this.appointments,
    this.sleep,
  });
  final DateTime date;
  final bool selected;
  final List<AppointmentModel> appointments;
  final SleepEntry? sleep;

  @override
  Widget build(BuildContext context) {
    final statuses = appointments
        .map((item) => appointmentDisplayStatus(item.status))
        .toSet()
        .take(3);
    final primaryStatus = statuses.firstOrNull;
    final statusColor = primaryStatus == null
        ? null
        : appointmentStatusColor(primaryStatus);
    return Semantics(
      label: '${formatAppointmentDate(date)}${selected ? ', selected' : ''}'
          '${appointments.isEmpty ? '' : ', ${appointments.length} appointment${appointments.length == 1 ? '' : 's'}'}'
          '${sleep == null ? '' : ', sleep logged'}',
      child: Container(
        key: ValueKey(
          'appointment-calendar-day-${date.year}-${date.month}-${date.day}',
        ),
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: selected
              ? HomePalette.softGold
              : statusColor?.withValues(alpha: .10) ?? Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: selected
              ? Border.all(color: statusColor ?? HomePalette.gold, width: 2)
              : statusColor == null
              ? null
              : Border.all(color: statusColor.withValues(alpha: .45)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${date.day}',
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            if (appointments.isNotEmpty || sleep != null) ...[
              const SizedBox(height: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (sleep != null)
                    Icon(
                      Icons.bedtime_rounded,
                      key: ValueKey(
                        'calendar-sleep-${date.year}-${date.month}-${date.day}',
                      ),
                      size: 9,
                      color: sleepQualityColor(sleep!.perceivedQuality),
                    ),
                  for (final status in statuses)
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: appointmentStatusColor(status),
                        shape: BoxShape.circle,
                      ),
                    ),
                  if (appointments.length > 1)
                    Text(
                      '${appointments.length}',
                      style: const TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SleepDayCard extends StatelessWidget {
  const _SleepDayCard({required this.entry, required this.onOpen});

  final SleepEntry entry;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final minutes = SleepCalculator.measures(entry).totalSleepMinutes;
    final face = sleepQualityFaces[(entry.perceivedQuality - 1).clamp(0, 4)];
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: _CalendarV2Palette.border),
      ),
      child: ListTile(
        onTap: onOpen,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Icon(
          Icons.bedtime_rounded,
          color: sleepQualityColor(entry.perceivedQuality),
        ),
        title: const Text(
          'Sleep',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: _CalendarV2Palette.ink,
          ),
        ),
        subtitle: Text(
          '${formatSleepDuration(minutes)} · ${face.$2} · '
          '${formatClockMinute(SleepGoalCalculator.minuteOfDay(entry.attemptedSleepAt))}'
          ' – ${formatClockMinute(SleepGoalCalculator.minuteOfDay(entry.finalWakeAt))}',
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}

class _StatusLegend extends StatelessWidget {
  const _StatusLegend({required this.appointments});

  final List<AppointmentModel> appointments;

  @override
  Widget build(BuildContext context) {
    final statuses = appointments
        .map((item) => appointmentDisplayStatus(item.status))
        .toSet();
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 6,
      children: [
        for (final status in statuses)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: appointmentStatusColor(status),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Text(_statusLabel(status), style: HomeTextStyles.caption),
            ],
          ),
      ],
    );
  }
}

class _SelectedDayAgenda extends StatelessWidget {
  const _SelectedDayAgenda({
    required this.date,
    required this.appointments,
    required this.onAppointmentTap,
    required this.onBook,
  });
  final DateTime date;
  final List<AppointmentModel> appointments;
  final ValueChanged<AppointmentModel> onAppointmentTap;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Appointments for this day',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: _CalendarV2Palette.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          formatAppointmentDate(date),
          style: const TextStyle(
            color: _CalendarV2Palette.muted,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 3),
        const Text(
          'Philippine Time (PHT)',
          style: TextStyle(
            color: _CalendarV2Palette.muted,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 12),
        if (appointments.isEmpty)
          _CalendarMessage(
            icon: Icons.event_available_outlined,
            title: 'No appointments on this date',
            message:
                'Choose another date or schedule a counseling appointment.',
            actionLabel: 'Book appointment',
            onAction: onBook,
          )
        else
          for (final item in appointments) ...[
            _AgendaCard(appointment: item, onTap: () => onAppointmentTap(item)),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _AgendaCard extends StatelessWidget {
  const _AgendaCard({required this.appointment, required this.onTap});
  final AppointmentModel appointment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = appointmentDisplayStatus(appointment.status);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('appointment-agenda-${appointment.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: _CalendarV2Palette.panel,
          child: Row(
            children: [
              Container(
                width: 5,
                height: 54,
                decoration: BoxDecoration(
                  color: appointmentStatusColor(status),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appointment.scheduledTime,
                      style: HomeTextStyles.cardTitle,
                    ),
                    const SizedBox(height: 4),
                    Text(appointment.location, style: HomeTextStyles.bodyMuted),
                    if ((appointment.counselorName ?? '').trim().isNotEmpty)
                      Text(
                        'Counselor: ${appointment.counselorName!.trim()}',
                        style: HomeTextStyles.bodyMuted,
                      ),
                    Text(
                      appointment.status,
                      style: TextStyle(
                        color: appointmentStatusColor(status),
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        decoration: status == AppointmentDisplayStatus.cancelled
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                color: _CalendarV2Palette.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

AppointmentModel? nextActiveAppointment(
  List<AppointmentModel> appointments, {
  required DateTime now,
}) {
  final candidates =
      appointments
          .where(
            (item) =>
                !item.scheduledAt.isBefore(now) &&
                const {
                  AppointmentDisplayStatus.pending,
                  AppointmentDisplayStatus.requested,
                  AppointmentDisplayStatus.upcoming,
                  AppointmentDisplayStatus.confirmed,
                  AppointmentDisplayStatus.rescheduleProposed,
                }.contains(appointmentDisplayStatus(item.status)),
          )
          .toList()
        ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
  return candidates.firstOrNull;
}

String _statusLabel(AppointmentDisplayStatus status) => switch (status) {
  AppointmentDisplayStatus.requested => 'Requested',
  AppointmentDisplayStatus.pending => 'Pending',
  AppointmentDisplayStatus.upcoming => 'Upcoming',
  AppointmentDisplayStatus.confirmed => 'Confirmed',
  AppointmentDisplayStatus.rescheduleProposed => 'Schedule update pending',
  AppointmentDisplayStatus.declined => 'Declined',
  AppointmentDisplayStatus.completed => 'Completed',
  AppointmentDisplayStatus.cancelled => 'Cancelled',
  AppointmentDisplayStatus.other => 'Other',
};

class _CalendarMessage extends StatelessWidget {
  const _CalendarMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(22),
    decoration: _CalendarV2Palette.panel,
    child: Column(
      children: [
        Icon(icon, size: 34, color: HomePalette.gold),
        const SizedBox(height: 9),
        Text(
          title,
          textAlign: TextAlign.center,
          style: HomeTextStyles.cardTitle,
        ),
        const SizedBox(height: 5),
        Text(
          message,
          textAlign: TextAlign.center,
          style: HomeTextStyles.bodyMuted,
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 12),
          FilledButton(
            onPressed: onAction,
            style: FilledButton.styleFrom(
              backgroundColor: _CalendarV2Palette.gold,
              foregroundColor: _CalendarV2Palette.ink,
              minimumSize: const Size(180, 48),
              textStyle: const TextStyle(fontWeight: FontWeight.w700),
            ),
            child: Text(actionLabel!),
          ),
        ],
      ],
    ),
  );
}

class _CachedWarning extends StatelessWidget {
  const _CachedWarning({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        const Expanded(
          child: Text(
            'Showing saved appointments. Refresh failed.',
            style: HomeTextStyles.bodyMuted,
          ),
        ),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}

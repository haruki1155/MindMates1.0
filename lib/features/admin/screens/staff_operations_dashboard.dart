import 'package:flutter/material.dart';

import '../../../models/appointment_queue_item.dart';
import '../../../models/pacc_availability_model.dart';
import '../../../repositories/admin_portal_repository.dart';
import '../domain/admin_management_models.dart';
import '../domain/portal_appointment_metrics.dart';
import '../theme/admin_theme.dart';
import '../widgets/staff_queue_refresh_button.dart';
import '../widgets/staff_queue_sync_notice.dart';
import '../widgets/staff_schedule_calendar.dart';
import 'admin_portal.dart';

/// Operational dashboard for PACC Staff. It deliberately does not query
/// users, assessments, reports, or counseling notes.
class StaffOperationsDashboardPage extends StatefulWidget {
  const StaffOperationsDashboardPage({
    super.key,
    required this.repository,
    required this.onNavigate,
  });

  final AdminPortalRepository repository;
  final ValueChanged<AdminPortalPage> onNavigate;

  @override
  State<StaffOperationsDashboardPage> createState() =>
      _StaffOperationsDashboardPageState();
}

class _StaffOperationsDashboardPageState
    extends State<StaffOperationsDashboardPage> {
  late Stream<List<AppointmentQueueItem>> _queue;
  late Stream<PaccAvailabilityModel?> _availability;
  late Stream<List<College>> _colleges;

  @override
  void initState() {
    super.initState();
    _bind();
  }

  void _bind() {
    _queue = widget.repository.watchPortalAppointmentQueue();
    _availability = widget.repository.watchPaccAvailability();
    _colleges = _safeWatchColleges(widget.repository);
  }

  static Stream<List<College>> _safeWatchColleges(
    AdminPortalRepository repository,
  ) {
    try {
      return repository.watchColleges().handleError((Object _, StackTrace _) {});
    } catch (_) {
      return Stream.value(const <College>[]);
    }
  }

  @override
  void didUpdateWidget(covariant StaffOperationsDashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.repository, oldWidget.repository)) {
      _bind();
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(28, 24, 28, 40),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: StreamBuilder<List<AppointmentQueueItem>>(
          stream: _queue,
          builder: (context, snapshot) {
            final appointments = snapshot.hasError
                ? const <AppointmentQueueItem>[]
                : snapshot.data ?? const <AppointmentQueueItem>[];
            return StreamBuilder<List<College>>(
              stream: _colleges,
              builder: (context, collegeSnapshot) {
                final collegeNames = <String, String>{
                  for (final college in collegeSnapshot.data ?? const <College>[])
                    college.id: college.name,
                };
                return StreamBuilder<PaccAvailabilityModel?>(
                  stream: _availability,
                  builder: (context, availabilitySnapshot) {
                    final availability = availabilitySnapshot.data;
                    // Always render the calendar shell. Connectivity or permission
                    // errors must be visible, not mistaken for an empty schedule.
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DashboardHeaderBar(
                          repository: widget.repository,
                        ),
                        const SizedBox(height: 16),
                        if (snapshot.hasError)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 16),
                            child: _ScheduleNotice(
                              'Live appointments could not be loaded. '
                              'Calendar counts are unavailable; check access or network.',
                              isError: true,
                            ),
                          )
                        else if (!snapshot.hasData)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 16),
                            child: _ScheduleNotice(
                              'Loading the staff appointment schedule…',
                            ),
                          )
                        else if (snapshot.data!.isEmpty &&
                            widget.repository.portalQueueSyncError.value != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: StaffQueueSyncNotice(
                              repository: widget.repository,
                            ),
                          )
                        else if (snapshot.data!.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 16),
                            child: _ScheduleNotice(
                              'No staff-safe schedule records are available. '
                              'If Admin shows appointments, choose Refresh schedules '
                              'to populate the Staff calendar.',
                            ),
                          ),
                        _DashboardContent(
                          appointments: appointments,
                          availability: availability,
                          collegeNames: collegeNames,
                          onNavigate: widget.onNavigate,
                        ),
                      ],
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    ),
  );
}

class _DashboardHeaderBar extends StatelessWidget {
  const _DashboardHeaderBar({required this.repository});

  final AdminPortalRepository repository;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 640;
      final subtitle = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Monthly counseling and testing schedule overview.',
            style: TextStyle(
              color: AdminColors.muted,
              fontSize: 14,
              height: 1.35,
            ),
          ),
        ],
      );
      final refresh = StaffQueueRefreshButton(repository: repository);
      if (compact) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            subtitle,
            const SizedBox(height: 12),
            refresh,
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: subtitle),
          const SizedBox(width: 16),
          refresh,
        ],
      );
    },
  );
}

class _ScheduleNotice extends StatelessWidget {
  const _ScheduleNotice(this.message, {this.isError = false});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: isError ? AdminColors.redBg : AdminColors.accentFaint,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(
        color: isError
            ? AdminColors.redBorder.withValues(alpha: 0.7)
            : AdminColors.border,
      ),
    ),
    child: Row(
      children: [
        Icon(
          isError ? Icons.error_outline : Icons.info_outline,
          size: 18,
          color: isError ? AdminColors.redFg : AdminColors.ink,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              color: isError ? AdminColors.redFg : AdminColors.ink,
              fontWeight: isError ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

class _DashboardContent extends StatelessWidget {
  const _DashboardContent({
    required this.appointments,
    required this.availability,
    required this.collegeNames,
    required this.onNavigate,
  });

  final List<AppointmentQueueItem> appointments;
  final PaccAvailabilityModel? availability;
  final Map<String, String> collegeNames;
  final ValueChanged<AdminPortalPage> onNavigate;

  static const _activeTestingStatuses = {
    'confirmed',
    'completed',
    'complete',
    'requested',
    'pending',
    'proposed',
    'upcoming',
    'reschedule_proposed',
  };

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final counselingAppointments = appointments
        .where((item) => !item.isTesting)
        .toList(growable: false);
    final testingEntries = appointments
        .where(
          (item) =>
              item.isTesting &&
              !item.isArchived &&
              _activeTestingStatuses.contains(item.status.trim().toLowerCase()),
        )
        .map(StaffScheduleEntry.fromTesting)
        .toList(growable: false);
    final metrics = PortalAppointmentMetrics.fromQueue(
      counselingAppointments,
      now,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 900
                ? 4
                : constraints.maxWidth >= 520
                    ? 2
                    : 1;
            const spacing = AdminSpacing.sm;
            final cardWidth =
                (constraints.maxWidth - (columns - 1) * spacing) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                _Metric(
                  width: cardWidth,
                  label: 'Today',
                  value: '${metrics.today}',
                  note: 'Confirmed for today',
                  icon: Icons.today_outlined,
                  iconBg: AdminColors.blueBg,
                  iconFg: AdminColors.blueFg,
                  onTap: () => onNavigate(AdminPortalPage.appointments),
                ),
                _Metric(
                  width: cardWidth,
                  label: 'Needs action',
                  value: '${metrics.needsAction}',
                  note: 'Pending review or adjustment',
                  icon: Icons.schedule_outlined,
                  iconBg: AdminColors.amberBg,
                  iconFg: AdminColors.amberFg,
                  onTap: () => onNavigate(AdminPortalPage.appointments),
                ),
                _Metric(
                  width: cardWidth,
                  label: 'Upcoming',
                  value: '${metrics.upcoming}',
                  note: 'Confirmed future dates',
                  icon: Icons.event_available_outlined,
                  iconBg: AdminColors.violetBg,
                  iconFg: AdminColors.violetFg,
                  onTap: () => onNavigate(AdminPortalPage.appointments),
                ),
                _Metric(
                  width: cardWidth,
                  label: 'Completed',
                  value: '${metrics.completed}',
                  note: 'Completed sessions',
                  icon: Icons.task_alt_outlined,
                  iconBg: AdminColors.greenBg,
                  iconFg: AdminColors.greenFg,
                  onTap: () => onNavigate(AdminPortalPage.appointments),
                ),
              ],
            );
          },
        ),
        if (availability != null) ...[
          const SizedBox(height: AdminSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) => PaccStaffScheduleMetric(
              width: constraints.maxWidth,
              availability: availability!,
              now: now,
            ),
          ),
        ],
        const SizedBox(height: 20),
        _Panel(
          title: 'Appointment calendar',
          action: OutlinedButton.icon(
            onPressed: () => onNavigate(AdminPortalPage.appointments),
            icon: const Icon(Icons.table_rows_outlined, size: 17),
            label: const Text('View appointment table'),
          ),
          child: StaffScheduleCalendar(
            counselingAppointments: counselingAppointments,
            testingAppointments: testingEntries,
            testingSchedulesConnected: true,
            collegeNames: collegeNames,
            availability: availability,
            onOpenAppointments: () => onNavigate(AdminPortalPage.appointments),
          ),
        ),
      ],
    );
  }
}

class PaccStaffScheduleMetric extends StatelessWidget {
  const PaccStaffScheduleMetric({
    super.key,
    required this.width,
    required this.availability,
    required this.now,
  });

  final double width;
  final PaccAvailabilityModel availability;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final resolved = availability.resolveScheduleAt(now);
    final unavailableCounselor =
        resolved.schedule.presence != CounselorPresence.inOffice;
    final value = !resolved.isOfficeOpen
        ? 'Closed'
        : unavailableCounselor
            ? 'Open — counselor unavailable'
            : resolved.canBookAppointments
                ? 'Open — appointments available'
                : 'Open — appointments unavailable';
    final note = resolved.source == PaccScheduleSource.override
        ? 'Schedule override for ${resolved.date}'
        : "Today's PACC schedule";
    final hours = resolved.schedule.enabled
        ? '${_formatScheduleTime(resolved.schedule.opensAt)} – ${_formatScheduleTime(resolved.schedule.closesAt)}'
        : null;
    final Color badgeBg;
    final Color badgeFg;
    final IconData statusIcon;
    if (!resolved.isOfficeOpen) {
      badgeBg = AdminColors.neutralBg;
      badgeFg = AdminColors.neutralFg;
      statusIcon = Icons.event_busy_outlined;
    } else if (unavailableCounselor || !resolved.canBookAppointments) {
      badgeBg = AdminColors.amberBg;
      badgeFg = AdminColors.amberFg;
      statusIcon = Icons.schedule_outlined;
    } else {
      badgeBg = AdminColors.greenBg;
      badgeFg = AdminColors.greenFg;
      statusIcon = Icons.check_circle_outline;
    }

    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: _box,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(statusIcon, color: badgeFg, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Schedule',
                  style: TextStyle(
                    color: AdminColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AdminColors.ink,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 10,
                  runSpacing: 2,
                  children: [
                    Text(
                      note,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AdminColors.muted,
                      ),
                    ),
                    if (hours != null)
                      Text(
                        'Hours: $hours',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AdminColors.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.width,
    required this.label,
    required this.value,
    required this.note,
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    this.onTap,
  });

  final double width;
  final String label;
  final String value;
  final String note;
  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Material(
      color: AdminColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AdminColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        color: AdminColors.muted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: AdminColors.ink,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AdminColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, color: iconFg, size: 19),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child, this.action});

  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: _box,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                  color: AdminColors.ink,
                ),
              ),
              ?action,
            ],
          ),
        ),
        const SizedBox(height: 16),
        child,
      ],
    ),
  );
}

String _formatScheduleTime(String raw) {
  final parts = raw.trim().split(':');
  if (parts.length != 2) return raw;
  final hour24 = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour24 == null || minute == null) return raw;
  final suffix = hour24 >= 12 ? 'PM' : 'AM';
  final hour12 = hour24 == 0
      ? 12
      : hour24 > 12
          ? hour24 - 12
          : hour24;
  return '$hour12:${minute.toString().padLeft(2, '0')} $suffix';
}

const _box = BoxDecoration(
  color: AdminColors.surface,
  borderRadius: BorderRadius.all(Radius.circular(12)),
  border: Border.fromBorderSide(BorderSide(color: AdminColors.border)),
);

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../models/appointment_queue_item.dart';
import '../../../models/pacc_availability_model.dart';
import '../domain/admin_status_presentation.dart';
import '../theme/admin_theme.dart';
import 'admin_status_badge.dart';

/// Only staff-safe scheduling metadata; no concerns or clinical notes.
enum StaffScheduleKind { counseling, testing }

class StaffScheduleEntry {
  const StaffScheduleEntry({
    required this.id,
    required this.scheduledAt,
    required this.kind,
    required this.timeLabel,
    required this.assignedCounselor,
    required this.status,
    this.studentDisplayName = '',
    this.collegeId = '',
  });

  final String id;
  final DateTime scheduledAt;
  final StaffScheduleKind kind;
  final String timeLabel;
  final String assignedCounselor;
  final String status;
  final String studentDisplayName;
  final String collegeId;

  factory StaffScheduleEntry.fromCounseling(AppointmentQueueItem item) =>
      StaffScheduleEntry(
        id: item.id,
        scheduledAt: item.scheduledAt,
        kind: StaffScheduleKind.counseling,
        timeLabel: item.scheduledTime,
        assignedCounselor: item.assignedCounselor ?? 'Unassigned',
        status: item.status,
        studentDisplayName: item.studentDisplayName,
        collegeId: item.collegeId,
      );

  factory StaffScheduleEntry.fromTesting(AppointmentQueueItem item) =>
      StaffScheduleEntry(
        id: item.id,
        scheduledAt: item.scheduledAt,
        kind: StaffScheduleKind.testing,
        timeLabel: item.scheduledTime,
        assignedCounselor: item.assignedCounselor ?? 'Unassigned',
        status: item.status,
        studentDisplayName: item.studentDisplayName,
        collegeId: item.collegeId,
      );
}

/// Plots verified counseling appointments. Testing may be plotted only when
/// a trusted source supplies entries and explicitly sets connected=true.
class StaffScheduleCalendar extends StatefulWidget {
  const StaffScheduleCalendar({
    super.key,
    required this.counselingAppointments,
    this.testingAppointments = const [],
    this.testingSchedulesConnected = false,
    this.initialMonth,
    this.collegeNames = const {},
    this.availability,
    this.onOpenAppointments,
  });

  final List<AppointmentQueueItem> counselingAppointments;
  final List<StaffScheduleEntry> testingAppointments;
  final bool testingSchedulesConnected;
  final DateTime? initialMonth;
  final Map<String, String> collegeNames;
  final PaccAvailabilityModel? availability;
  final VoidCallback? onOpenAppointments;

  @override
  State<StaffScheduleCalendar> createState() => _StaffScheduleCalendarState();
}

class _StaffScheduleCalendarState extends State<StaffScheduleCalendar> {
  static const _confirmedStatuses = {'confirmed', 'completed', 'complete'};
  static const _pendingStatuses = {
    'requested',
    'pending',
    'upcoming',
    'reschedule_proposed',
  };

  late DateTime _month;
  late DateTime _selected;

  final OverlayPortalController _hoverOverlayController =
      OverlayPortalController();
  DateTime? _hoveredDate;
  Rect? _hoveredCellRect;
  Size? _overlaySize;
  Timer? _hoverDismissTimer;
  bool _pointerInCell = false;
  bool _pointerInOverlay = false;
  ScrollPosition? _scrollPosition;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialMonth ?? DateTime.now();
    _month = DateTime(initial.year, initial.month);
    _selected = DateTime(initial.year, initial.month, initial.day);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextPosition = Scrollable.maybeOf(context)?.position;
    if (!identical(_scrollPosition, nextPosition)) {
      _scrollPosition?.removeListener(_handleParentScroll);
      _scrollPosition = nextPosition;
      _scrollPosition?.addListener(_handleParentScroll);
    }
  }

  @override
  void dispose() {
    _hoverDismissTimer?.cancel();
    _scrollPosition?.removeListener(_handleParentScroll);
    super.dispose();
  }

  void _handleParentScroll() {
    if (_hoveredDate != null || _hoverOverlayController.isShowing) {
      _dismissHover();
    }
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String _dateKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  static bool _isPendingStatus(String status) =>
      _pendingStatuses.contains(status.trim().toLowerCase());

  static bool _isConfirmedCounseling(StaffScheduleEntry entry) =>
      entry.kind == StaffScheduleKind.counseling &&
      _confirmedStatuses.contains(entry.status.trim().toLowerCase());

  static bool _isPendingCounseling(StaffScheduleEntry entry) =>
      entry.kind == StaffScheduleKind.counseling &&
      _isPendingStatus(entry.status);

  List<StaffScheduleEntry> get _entries {
    final counseling = widget.counselingAppointments.where((item) {
      if (item.isArchived) return false;
      final normalized = item.status.trim().toLowerCase();
      // Display pending requests separately, never as confirmed bookings.
      return _confirmedStatuses.contains(normalized) ||
          _pendingStatuses.contains(normalized);
    }).map(StaffScheduleEntry.fromCounseling);
    final entries = <StaffScheduleEntry>[
      ...counseling,
      if (widget.testingSchedulesConnected)
        ...widget.testingAppointments.where(
          (entry) => entry.kind == StaffScheduleKind.testing,
        ),
    ];
    entries.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return entries;
  }

  void _moveMonth(int offset) {
    _dismissHover();
    final next = DateTime(_month.year, _month.month + offset);
    setState(() {
      _month = next;
      _selected = next;
    });
  }

  void _jumpToToday() {
    _dismissHover();
    final now = DateTime.now();
    setState(() {
      _month = DateTime(now.year, now.month);
      _selected = DateTime(now.year, now.month, now.day);
    });
  }

  void _enterDateCell(DateTime date, BuildContext cellContext) {
    _hoverDismissTimer?.cancel();
    _pointerInCell = true;
    final box = cellContext.findRenderObject() as RenderBox?;
    final overlayBox =
        Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    if (box == null ||
        !box.hasSize ||
        overlayBox == null ||
        !overlayBox.hasSize) {
      return;
    }
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlayBox);
    final rect = topLeft & box.size;
    setState(() {
      _hoveredDate = date;
      _hoveredCellRect = rect;
      _overlaySize = overlayBox.size;
    });
    if (!_hoverOverlayController.isShowing) {
      _hoverOverlayController.show();
    }
  }

  void _exitDateCell(DateTime date) {
    if (_hoveredDate != null && _sameDay(_hoveredDate!, date)) {
      _pointerInCell = false;
      _scheduleDismissHover();
    }
  }

  void _enterOverlayCard() {
    _hoverDismissTimer?.cancel();
    _pointerInOverlay = true;
  }

  void _exitOverlayCard() {
    _pointerInOverlay = false;
    _scheduleDismissHover();
  }

  void _scheduleDismissHover() {
    _hoverDismissTimer?.cancel();
    _hoverDismissTimer = Timer(const Duration(milliseconds: 140), () {
      if (!mounted || _pointerInCell || _pointerInOverlay) return;
      _dismissHover();
    });
  }

  void _dismissHover() {
    _hoverDismissTimer?.cancel();
    _pointerInCell = false;
    _pointerInOverlay = false;
    if (_hoverOverlayController.isShowing) {
      _hoverOverlayController.hide();
    }
    if (mounted && _hoveredDate != null) {
      setState(() {
        _hoveredDate = null;
        _hoveredCellRect = null;
      });
    }
  }

  void _selectDate(DateTime date, {bool dismissHover = false}) {
    if (dismissHover) {
      _dismissHover();
    }
    setState(() => _selected = date);
  }

  String _time(BuildContext context, StaffScheduleEntry entry) =>
      entry.timeLabel.trim().isNotEmpty
          ? entry.timeLabel.trim()
          : TimeOfDay.fromDateTime(entry.scheduledAt).format(context);

  String _detail(BuildContext context, StaffScheduleEntry entry) {
    final pending = _isPendingStatus(entry.status);
    return '${_time(context, entry)} · '
        '${entry.kind == StaffScheduleKind.counseling ? 'Counseling' : 'Testing'}'
        ' · ${entry.assignedCounselor}'
        '${pending ? ' · Pending (unconfirmed)' : ''}';
  }

  String? _resolveCollegeLabel(StaffScheduleEntry entry) {
    final trimmed = entry.collegeId.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return widget.collegeNames[trimmed] ?? 'College not available';
  }

  _DatePaccScheduleSummary? _resolvePaccDay(DateTime date) {
    final availability = widget.availability;
    if (availability == null) return null;
    final key = _dateKey(date);
    PaccDateOverride? override;
    for (final item in availability.overrides) {
      if (item.date == key) {
        override = item;
        break;
      }
    }
    if (override == null &&
        availability.overrides.isEmpty &&
        availability.blackoutDates.contains(key)) {
      override = PaccDateOverride(date: key, closedAllDay: true);
    }
    final schedule = override?.closedAllDay == true
        ? PaccDaySchedule.closed
        : override?.schedule ??
            availability.effectiveWeekdays[date.weekday] ??
            PaccDaySchedule.closed;
    final isOverride = override != null;
    if (!schedule.enabled) {
      final reason = override?.reason.trim() ?? '';
      return _DatePaccScheduleSummary(
        label: reason.isNotEmpty ? 'Closed · $reason' : 'PACC Closed',
        tone: AdminSemanticTone.neutral,
        icon: Icons.event_busy_outlined,
        isOverride: isOverride,
      );
    }
    final hours =
        '${_format24HourTime(schedule.opensAt)} – ${_format24HourTime(schedule.closesAt)}';
    if (schedule.presence != CounselorPresence.inOffice) {
      return _DatePaccScheduleSummary(
        label: 'Open ($hours) · Counselor unavailable',
        tone: AdminSemanticTone.amber,
        icon: Icons.schedule_outlined,
        isOverride: isOverride,
      );
    }
    if (!schedule.appointmentsEnabled) {
      return _DatePaccScheduleSummary(
        label: 'Open ($hours) · Appointments unavailable',
        tone: AdminSemanticTone.amber,
        icon: Icons.schedule_outlined,
        isOverride: isOverride,
      );
    }
    return _DatePaccScheduleSummary(
      label: 'PACC Open · $hours',
      tone: AdminSemanticTone.green,
      icon: Icons.check_circle_outline,
      isOverride: isOverride,
    );
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    final today = DateTime.now();
    final first = DateTime(_month.year, _month.month);
    final gridStart = first.subtract(Duration(days: first.weekday - 1));
    final selected =
        entries.where((item) => _sameDay(item.scheduledAt, _selected)).toList();
    final selectedPacc = _resolvePaccDay(_selected);

    return OverlayPortal(
      controller: _hoverOverlayController,
      overlayChildBuilder: (overlayContext) =>
          _buildHoverOverlay(overlayContext, entries, today),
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
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      MaterialLocalizations.of(context).formatMonthYear(_month),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                            color: AdminColors.ink,
                          ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.testingSchedulesConnected
                          ? 'Counseling and testing schedules'
                          : 'Counseling schedules and pending requests · Testing schedules not yet connected',
                      style: const TextStyle(
                        color: AdminColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                Container(
                  decoration: BoxDecoration(
                    color: AdminColors.canvas,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AdminColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Previous month',
                        onPressed: () => _moveMonth(-1),
                        icon: const Icon(Icons.chevron_left, size: 20),
                        visualDensity: VisualDensity.compact,
                      ),
                      Container(width: 1, height: 22, color: AdminColors.border),
                      TextButton(
                        onPressed: _jumpToToday,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(64, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        child: const Text(
                          'Today',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Container(width: 1, height: 22, color: AdminColors.border),
                      IconButton(
                        tooltip: 'Next month',
                        onPressed: () => _moveMonth(1),
                        icon: const Icon(Icons.chevron_right, size: 20),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const _CalendarLegendItem(
                color: AdminColors.blueFg,
                background: AdminColors.blueBg,
                border: AdminColors.blueBorder,
                label: 'Confirmed / Completed',
              ),
              const _CalendarLegendItem(
                color: AdminColors.amberFg,
                background: AdminColors.amberBg,
                border: AdminColors.amberBorder,
                label: 'Pending request',
              ),
              if (widget.testingSchedulesConnected)
                const _CalendarLegendItem(
                  color: AdminColors.violetFg,
                  background: AdminColors.violetBg,
                  border: AdminColors.violetBorder,
                  label: 'Testing',
                ),
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.ads_click_outlined,
                    size: 14,
                    color: AdminColors.muted,
                  ),
                  SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      'Hover a date to expand full details · Click to pin below',
                      style: TextStyle(color: AdminColors.muted, fontSize: 11.5),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 680;
              final width = constraints.maxWidth / 7;
              return Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: AdminColors.canvas,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AdminColors.border),
                    ),
                    child: Row(
                      children: [
                        for (final weekday in const [
                          'Mon',
                          'Tue',
                          'Wed',
                          'Thu',
                          'Fri',
                          'Sat',
                          'Sun',
                        ])
                          Expanded(
                            child: Center(
                              child: Text(
                                weekday,
                                style: TextStyle(
                                  fontSize: compact ? 10.5 : 12,
                                  fontWeight: FontWeight.w800,
                                  color: weekday == 'Sat' || weekday == 'Sun'
                                      ? AdminColors.muted
                                      : AdminColors.ink,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (var week = 0; week < 6; week++)
                    Row(
                      children: [
                        for (var day = 0; day < 7; day++)
                          _buildDay(
                            context,
                            gridStart.add(Duration(days: week * 7 + day)),
                            entries,
                            today,
                            width,
                            compact,
                          ),
                      ],
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AdminColors.canvas,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AdminColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.event_note_outlined,
                            size: 18,
                            color: AdminColors.accentStrong,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Schedule details · ${MaterialLocalizations.of(context).formatMediumDate(_selected)}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      if (selectedPacc != null)
                        _PaccDayPill(summary: selectedPacc),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (selected.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: AdminColors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AdminColors.border),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.calendar_today_outlined,
                          size: 16,
                          color: AdminColors.muted,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'No confirmed counseling appointments on this date.',
                            style: TextStyle(color: AdminColors.muted),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Column(
                    children: [
                      for (var i = 0; i < selected.length; i++) ...[
                        _ScheduleEntryCard(
                          detailLine: _detail(context, selected[i]),
                          entry: selected[i],
                          collegeLabel: _resolveCollegeLabel(selected[i]),
                        ),
                        if (i < selected.length - 1) const SizedBox(height: 8),
                      ],
                    ],
                  ),
              ],
            ),
          ),
          if (!widget.testingSchedulesConnected) ...[
            const SizedBox(height: 12),
            const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 15, color: AdminColors.muted),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Testing dates are currently arranged outside MindMate. '
                    'They will be plotted after PACC connects an official testing schedule source.',
                    style: TextStyle(fontSize: 12, color: AdminColors.muted),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHoverOverlay(
    BuildContext overlayContext,
    List<StaffScheduleEntry> entries,
    DateTime today,
  ) {
    final hoveredDate = _hoveredDate;
    final rect = _hoveredCellRect;
    final overlaySize = _overlaySize;
    if (hoveredDate == null || rect == null || overlaySize == null) {
      return const SizedBox.shrink();
    }

    final daily =
        entries.where((item) => _sameDay(item.scheduledAt, hoveredDate)).toList();
    final counselingCount = daily.where(_isConfirmedCounseling).length;
    final pendingCount = daily.where(_isPendingCounseling).length;
    final testingCount =
        daily.where((item) => item.kind == StaffScheduleKind.testing).length;
    final paccStatus = _resolvePaccDay(hoveredDate);
    final isToday = _sameDay(hoveredDate, today);
    final isSelected = _sameDay(hoveredDate, _selected);
    final dateKey = _dateKey(hoveredDate);

    const edgeMargin = 12.0;
    const bridgeGap = 6.0;
    final maxAllowedWidth =
        (overlaySize.width - edgeMargin * 2).clamp(240.0, 390.0);
    final cardWidth =
        daily.isEmpty ? maxAllowedWidth.clamp(240.0, 320.0) : maxAllowedWidth;
    final maxLeft =
        (overlaySize.width - cardWidth - edgeMargin).clamp(edgeMargin, double.infinity);
    final left = (rect.center.dx - cardWidth / 2).clamp(edgeMargin, maxLeft);

    final estimatedHeight = daily.isEmpty
        ? 190.0
        : (170.0 + daily.length * 90.0).clamp(220.0, 400.0);
    final spaceBelow = overlaySize.height - rect.bottom - edgeMargin;
    final spaceAbove = rect.top - edgeMargin;
    final openUpward = spaceBelow < estimatedHeight && spaceAbove > spaceBelow;
    final maxPossibleHeight =
        (overlaySize.height - edgeMargin * 2 - bridgeGap).clamp(120.0, 420.0);
    final availableVertical = (openUpward ? spaceAbove : spaceBelow) - bridgeGap;
    final maxCardHeight = availableVertical.clamp(120.0, maxPossibleHeight);

    return Positioned(
      left: left,
      top: openUpward ? null : rect.bottom,
      bottom: openUpward ? (overlaySize.height - rect.top) : null,
      width: cardWidth,
      child: MouseRegion(
        onEnter: (_) => _enterOverlayCard(),
        onExit: (_) => _exitOverlayCard(),
        child: Padding(
          padding: EdgeInsets.only(
            top: openUpward ? 0 : bridgeGap,
            bottom: openUpward ? bridgeGap : 0,
          ),
          child: TweenAnimationBuilder<double>(
            key: ValueKey('staff-day-hover-anim-$dateKey'),
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            builder: (context, t, child) => Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: 0.93 + (0.07 * t),
                alignment:
                    openUpward ? Alignment.bottomCenter : Alignment.topCenter,
                child: child,
              ),
            ),
            child: Material(
            key: Key('staff-day-hover-card-$dateKey'),
            color: AdminColors.surface,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(
                color: AdminColors.accentStrong,
                width: 1.5,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AdminColors.surface,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: AdminColors.ink.withValues(alpha: 0.14),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                  BoxShadow(
                    color: AdminColors.ink.withValues(alpha: 0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxCardHeight),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Expanded Card Header
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      decoration: const BoxDecoration(
                        color: AdminColors.accentFaint,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(12.5),
                        ),
                        border: Border(
                          bottom: BorderSide(color: AdminColors.border),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  MaterialLocalizations.of(context)
                                      .formatFullDate(hoveredDate),
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                    color: AdminColors.ink,
                                  ),
                                ),
                              ),
                              if (isToday)
                                Container(
                                  margin: const EdgeInsets.only(left: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AdminColors.ink,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'Today',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              if (daily.isEmpty)
                                const _MicroCountBadge(
                                  label: '0 scheduled',
                                  bg: AdminColors.neutralBg,
                                  fg: AdminColors.neutralFg,
                                  border: AdminColors.neutralBorder,
                                )
                              else ...[
                                if (counselingCount > 0)
                                  _MicroCountBadge(
                                    label: '$counselingCount counseling',
                                    bg: AdminColors.blueBg,
                                    fg: AdminColors.blueFg,
                                    border: AdminColors.blueBorder,
                                  ),
                                if (pendingCount > 0)
                                  _MicroCountBadge(
                                    label: '$pendingCount pending',
                                    bg: AdminColors.amberBg,
                                    fg: AdminColors.amberFg,
                                    border: AdminColors.amberBorder,
                                  ),
                                if (widget.testingSchedulesConnected &&
                                    testingCount > 0)
                                  _MicroCountBadge(
                                    label: '$testingCount testing',
                                    bg: AdminColors.violetBg,
                                    fg: AdminColors.violetFg,
                                    border: AdminColors.violetBorder,
                                  ),
                              ],
                              if (paccStatus != null)
                                _PaccDayPill(summary: paccStatus, compact: true),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Expanded Card Body
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(12),
                        child: daily.isEmpty
                            ? const Row(
                                children: [
                                  Icon(
                                    Icons.event_available_outlined,
                                    size: 16,
                                    color: AdminColors.muted,
                                  ),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'No scheduled appointments on this date.',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: AdminColors.muted,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (var i = 0; i < daily.length; i++) ...[
                                    _ScheduleEntryCard(
                                      detailLine: _detail(context, daily[i]),
                                      entry: daily[i],
                                      collegeLabel:
                                          _resolveCollegeLabel(daily[i]),
                                      compact: true,
                                    ),
                                    if (i < daily.length - 1)
                                      const SizedBox(height: 8),
                                  ],
                                ],
                              ),
                      ),
                    ),
                    // Expanded Card Footer
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: const BoxDecoration(
                        color: AdminColors.canvas,
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(12.5),
                        ),
                        border: Border(
                          top: BorderSide(color: AdminColors.border),
                        ),
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              isSelected
                                  ? 'Pinned in details below'
                                  : 'Click date to pin details below',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AdminColors.muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (!isSelected)
                                  TextButton(
                                    onPressed: () => _selectDate(
                                      hoveredDate,
                                      dismissHover: true,
                                    ),
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(0, 28),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: const Text(
                                      'Pin date',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                if (widget.onOpenAppointments != null &&
                                    daily.isNotEmpty) ...[
                                  const SizedBox(width: 4),
                                  TextButton(
                                    onPressed: () {
                                      _dismissHover();
                                      widget.onOpenAppointments?.call();
                                    },
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(0, 28),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: const Text(
                                      'View table →',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: AdminColors.accentStrong,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildDay(
    BuildContext context,
    DateTime date,
    List<StaffScheduleEntry> all,
    DateTime today,
    double width,
    bool compact,
  ) {
    final daily = all.where((item) => _sameDay(item.scheduledAt, date)).toList();
    final counseling = daily.where(_isConfirmedCounseling).length;
    final pending = daily.where(_isPendingCounseling).length;
    final testing =
        daily.where((item) => item.kind == StaffScheduleKind.testing).length;
    final total = daily.length;
    final active = _sameDay(date, _selected);
    final isToday = _sameDay(date, today);
    final isHovered = _hoveredDate != null && _sameDay(date, _hoveredDate!);
    final inMonth = date.month == _month.month && date.year == _month.year;
    final dateKey = _dateKey(date);
    final semanticsSummary = daily.isEmpty
        ? '${MaterialLocalizations.of(context).formatMediumDate(date)}, No scheduled appointments'
        : '${MaterialLocalizations.of(context).formatMediumDate(date)}, ${daily.map((item) => _detail(context, item)).join('; ')}';

    final fillColor = active
        ? AdminColors.accentSoft
        : isHovered
            ? AdminColors.accentFaint
            : inMonth
                ? AdminColors.surface
                : AdminColors.canvas;
    final borderColor = active || isHovered
        ? AdminColors.accentStrong
        : isToday
            ? AdminColors.ink.withValues(alpha: 0.45)
            : AdminColors.border;

    return SizedBox(
      width: width,
      height: compact ? 76 : 108,
      child: Padding(
        padding: const EdgeInsets.all(2.5),
        child: Semantics(
          button: true,
          selected: active,
          label: semanticsSummary,
          child: Builder(
            builder: (cellContext) => MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => _enterDateCell(date, cellContext),
              onExit: (_) => _exitDateCell(date),
              child: AnimatedScale(
                scale: isHovered ? 1.04 : 1.0,
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOutCubic,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  curve: Curves.easeOut,
                  decoration: BoxDecoration(
                    color: fillColor,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: borderColor,
                      width: active || isHovered ? 1.5 : 1,
                    ),
                    boxShadow: isHovered
                        ? [
                            BoxShadow(
                              color: AdminColors.ink.withValues(alpha: 0.12),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : const [],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      key: Key('staff-day-$dateKey'),
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _selectDate(date),
                      child: Padding(
                        padding: EdgeInsets.all(compact ? 4 : 7),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (isToday)
                                  Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: compact ? 4 : 6,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AdminColors.ink,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '${date.day}',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: compact ? 10.5 : 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  )
                                else
                                  Text(
                                    '${date.day}',
                                    style: TextStyle(
                                      color: inMonth
                                          ? AdminColors.ink
                                          : AdminColors.muted,
                                      fontSize: compact ? 11 : 13,
                                      fontWeight: active
                                          ? FontWeight.w900
                                          : FontWeight.w700,
                                    ),
                                  ),
                                if (!compact && isToday) ...[
                                  const SizedBox(width: 4),
                                  const Flexible(
                                    child: Text(
                                      'Today',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: AdminColors.muted,
                                      ),
                                    ),
                                  ),
                                ],
                                const Spacer(),
                                if (total > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: active
                                          ? AdminColors.surface
                                          : AdminColors.surfaceMuted,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '$total',
                                      style: TextStyle(
                                        fontSize: compact ? 9.5 : 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: AdminColors.ink,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Expanded(
                              child: SingleChildScrollView(
                                physics: const NeverScrollableScrollPhysics(),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (counseling > 0)
                                      _DayCountPill(
                                        label: compact
                                            ? '$counseling C'
                                            : '$counseling counseling',
                                        bg: AdminColors.blueBg,
                                        fg: AdminColors.blueFg,
                                        compact: compact,
                                      ),
                                    if (pending > 0) ...[
                                      if (counseling > 0)
                                        const SizedBox(height: 2.5),
                                      _DayCountPill(
                                        label: compact
                                            ? '$pending P'
                                            : '$pending pending',
                                        bg: AdminColors.amberBg,
                                        fg: AdminColors.amberFg,
                                        compact: compact,
                                      ),
                                    ],
                                    if (widget.testingSchedulesConnected &&
                                        testing > 0) ...[
                                      if (counseling > 0 || pending > 0)
                                        const SizedBox(height: 2.5),
                                      _DayCountPill(
                                        label: compact
                                            ? '$testing T'
                                            : '$testing testing',
                                        bg: AdminColors.violetBg,
                                        fg: AdminColors.violetFg,
                                        compact: compact,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DayCountPill extends StatelessWidget {
  const _DayCountPill({
    required this.label,
    required this.bg,
    required this.fg,
    required this.compact,
  });

  final String label;
  final Color bg;
  final Color fg;
  final bool compact;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 4 : 6,
          vertical: compact ? 1 : 2,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: compact ? 9.5 : 10.5,
            fontWeight: FontWeight.w700,
            color: fg,
            height: 1.2,
          ),
        ),
      );
}

class _ScheduleEntryCard extends StatelessWidget {
  const _ScheduleEntryCard({
    required this.detailLine,
    required this.entry,
    this.collegeLabel,
    this.compact = false,
  });

  final String detailLine;
  final StaffScheduleEntry entry;
  final String? collegeLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isCounseling = entry.kind == StaffScheduleKind.counseling;
    final studentName = entry.studentDisplayName.trim();
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 10 : 12),
      decoration: BoxDecoration(
        color: AdminColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: compact ? 28 : 32,
                height: compact ? 28 : 32,
                decoration: BoxDecoration(
                  color: isCounseling
                      ? AdminColors.blueBg
                      : AdminColors.violetBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isCounseling
                      ? Icons.forum_outlined
                      : Icons.fact_check_outlined,
                  size: compact ? 15 : 17,
                  color: isCounseling
                      ? AdminColors.blueFg
                      : AdminColors.violetFg,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      detailLine,
                      style: TextStyle(
                        fontSize: compact ? 12.5 : 13.5,
                        fontWeight: FontWeight.w800,
                        color: AdminColors.ink,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AdminStatusBadge.fromStatus(
                          domain: AdminStatusDomain.appointment,
                          status: entry.status,
                          compact: true,
                        ),
                        if (studentName.isNotEmpty)
                          _MetaTag(
                            icon: Icons.person_outline,
                            label: studentName,
                          ),
                        if (collegeLabel != null)
                          _MetaTag(
                            icon: Icons.school_outlined,
                            label: collegeLabel!,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaTag extends StatelessWidget {
  const _MetaTag({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: AdminColors.canvas,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: AdminColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12.5, color: AdminColors.muted),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AdminColors.ink,
                ),
              ),
            ),
          ],
        ),
      );
}

class _MicroCountBadge extends StatelessWidget {
  const _MicroCountBadge({
    required this.label,
    required this.bg,
    required this.fg,
    required this.border,
  });

  final String label;
  final Color bg;
  final Color fg;
  final Color border;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: border.withValues(alpha: 0.65)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      );
}

class _CalendarLegendItem extends StatelessWidget {
  const _CalendarLegendItem({
    required this.color,
    required this.background,
    required this.border,
    required this.label,
  });

  final Color color;
  final Color background;
  final Color border;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 11,
            height: 11,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(3.5),
              border: Border.all(color: border),
            ),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      );
}

class _DatePaccScheduleSummary {
  const _DatePaccScheduleSummary({
    required this.label,
    required this.tone,
    required this.icon,
    required this.isOverride,
  });

  final String label;
  final AdminSemanticTone tone;
  final IconData icon;
  final bool isOverride;
}

class _PaccDayPill extends StatelessWidget {
  const _PaccDayPill({required this.summary, this.compact = false});

  final _DatePaccScheduleSummary summary;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final presentation = AdminStatusPresentation.fromTone(
      tone: summary.tone,
      label: summary.isOverride ? '${summary.label} (Override)' : summary.label,
      icon: summary.icon,
    );
    return AdminStatusBadge(presentation: presentation, compact: compact);
  }
}

String _format24HourTime(String raw) {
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

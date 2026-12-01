import 'package:flutter/material.dart';

import '../../../models/appointment_queue_item.dart';
import '../../../repositories/admin_portal_repository.dart';
import '../domain/admin_management_models.dart';
import '../domain/admin_status_presentation.dart';
import '../domain/portal_appointment_metrics.dart';
import '../theme/admin_theme.dart';
import '../widgets/admin_status_badge.dart';
import '../widgets/staff_queue_refresh_button.dart';
import '../widgets/staff_queue_sync_notice.dart';

/// Staff-only operational projection. No direct clinical appointment reads.
class StaffAppointmentsPage extends StatefulWidget {
  const StaffAppointmentsPage({super.key, required this.repository});

  final AdminPortalRepository repository;

  @override
  State<StaffAppointmentsPage> createState() => _StaffAppointmentsPageState();
}

class _StaffAppointmentsPageState extends State<StaffAppointmentsPage> {
  String _filter = 'All';
  String _college = 'all';
  bool _sortAscending = true;
  final _search = TextEditingController();
  late Stream<List<AppointmentQueueItem>> _queue;
  late Stream<List<College>> _colleges;

  @override
  void initState() {
    super.initState();
    _bind();
  }

  void _bind() {
    // Do not re-run the refreshPortalAppointmentQueue callable on every
    // keystroke or filter change.
    _queue = widget.repository.watchPortalAppointmentQueue();
    _colleges = widget.repository.watchColleges();
  }

  @override
  void didUpdateWidget(covariant StaffAppointmentsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.repository, oldWidget.repository)) _bind();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _resetFilters() {
    _search.clear();
    setState(() {
      _filter = 'All';
      _college = 'all';
      _sortAscending = true;
    });
  }

  @override
  Widget build(BuildContext context) => _PageFrame(
    child: StreamBuilder<List<AppointmentQueueItem>>(
      stream: _queue,
      builder: (context, snapshot) {
        if (!snapshot.hasData && !snapshot.hasError) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        // Keep the operational table and filters visible even when the
        // private-safe queue is temporarily unavailable. Never show stale
        // or fabricated appointments as confirmed data.
        final records = snapshot.hasError
            ? const <AppointmentQueueItem>[]
            : (snapshot.data ?? const <AppointmentQueueItem>[])
                  .where((item) => !item.isTesting)
                  .toList(growable: false);
        return StreamBuilder<List<College>>(
          stream: _colleges,
          builder: (context, collegeSnapshot) {
            // College catalog is public, but the queue remains the only
            // source of actual appointment/college associations.
            final catalog = collegeSnapshot.data ?? const <College>[];
            final known = {
              for (final college in catalog) college.id: college.name,
            };
            // Offer every active college, including those with zero bookings,
            // and preserve historical appointment IDs missing from the catalog.
            final ids =
                <String>{
                  for (final college in catalog)
                    if (college.active) college.id,
                  for (final item in records)
                    if (item.collegeId.trim().isNotEmpty) item.collegeId.trim(),
                }.toList()..sort(
                  (a, b) => (known[a] ?? 'College not available').compareTo(
                    known[b] ?? 'College not available',
                  ),
                );
            final knownSelection =
                _college == 'all' ||
                _college == 'unassigned' ||
                ids.contains(_college);
            final selectedCollege = knownSelection ? _college : 'all';
            final query = _search.text.trim().toLowerCase();
            final now = DateTime.now();
            final visible = records.where((item) {
              if (!_matches(item, now, _filter)) {
                return false;
              }
              if (selectedCollege == 'unassigned' &&
                  item.collegeId.trim().isNotEmpty) {
                return false;
              }
              if (selectedCollege != 'all' &&
                  selectedCollege != 'unassigned' &&
                  item.collegeId != selectedCollege) {
                return false;
              }
              return query.isEmpty ||
                  item.studentDisplayName.toLowerCase().contains(query) ||
                  (item.assignedCounselor ?? '').toLowerCase().contains(query);
            }).toList()
              ..sort(
                (a, b) => _sortAscending
                    ? a.scheduledAt.compareTo(b.scheduledAt)
                    : b.scheduledAt.compareTo(a.scheduledAt),
              );
            final metrics = PortalAppointmentMetrics.fromQueue(records, now);
            final hasActiveFilters = _filter != 'All' ||
                selectedCollege != 'all' ||
                query.isNotEmpty ||
                !_sortAscending;
            final activeCollegeLabel = selectedCollege == 'all'
                ? null
                : selectedCollege == 'unassigned'
                    ? 'Unassigned college'
                    : (known[selectedCollege] ?? 'College not available');

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _AppointmentsHeaderBar(repository: widget.repository),
                const SizedBox(height: 16),
                ValueListenableBuilder<String?>(
                  valueListenable: widget.repository.portalQueueSyncError,
                  builder: (context, code, _) => code == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: StaffQueueSyncNotice(
                            repository: widget.repository,
                          ),
                        ),
                ),
                if (snapshot.hasError)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: _NoticeBanner(
                      message:
                          'Live appointments could not be loaded. '
                          'Check Staff access, Firestore rules, or network connectivity.',
                      isError: true,
                    ),
                  )
                else if (records.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: _NoticeBanner(
                      message:
                          'No staff-safe schedule records are available. '
                          'If Admin shows appointments, choose Refresh schedules.',
                    ),
                  ),
                _AppointmentsKpiStrip(
                  metrics: metrics,
                  activeFilter: _filter,
                  onSelectFilter: (filter) => setState(
                    () => _filter = _filter == filter ? 'All' : filter,
                  ),
                ),
                const SizedBox(height: 16),
                _FilterToolbarCard(
                  filter: _filter,
                  metrics: metrics,
                  totalActiveCount:
                      records.where((record) => !record.isArchived).length,
                  visibleCount: visible.length,
                  searchController: _search,
                  selectedCollege: selectedCollege,
                  collegeIds: ids,
                  collegeNames: known,
                  sortAscending: _sortAscending,
                  hasActiveFilters: hasActiveFilters,
                  onSelectFilter: (next) => setState(() => _filter = next),
                  onSearchChanged: () => setState(() {}),
                  onCollegeChanged: (value) =>
                      setState(() => _college = value ?? 'all'),
                  onToggleSort: () =>
                      setState(() => _sortAscending = !_sortAscending),
                  onResetFilters: _resetFilters,
                ),
                const SizedBox(height: 16),
                StaffAppointmentTable(
                  items: visible,
                  collegeNames: known,
                  activeFilterLabel:
                      _filter == 'All' ? 'All appointments' : _filter,
                  activeCollegeLabel: activeCollegeLabel,
                  hasError: snapshot.hasError,
                  emptyMessage: visible.isEmpty
                      ? (snapshot.hasError
                          ? 'Appointment data is unavailable, not an empty schedule.'
                          : 'No appointments match these filters.')
                      : null,
                  onResetFilters:
                      hasActiveFilters && !snapshot.hasError
                          ? _resetFilters
                          : null,
                ),
              ],
            );
          },
        );
      },
    ),
  );
}

bool _matches(AppointmentQueueItem item, DateTime now, String filter) {
  final status = item.status.trim().toLowerCase();
  final day = DateTime(
    item.scheduledAt.year,
    item.scheduledAt.month,
    item.scheduledAt.day,
  );
  final today = DateTime(now.year, now.month, now.day);
  return switch (filter) {
    'All' => !item.isArchived,
    'Completed' => status == 'completed' || status == 'complete',
    'Cancelled' => status == 'cancelled' || status == 'canceled',
    'Today' => !item.isArchived && status == 'confirmed' && day == today,
    'Upcoming' =>
      !item.isArchived && status == 'confirmed' && day.isAfter(today),
    _ =>
      !item.isArchived &&
          status != 'completed' &&
          status != 'complete' &&
          status != 'cancelled' &&
          status != 'canceled' &&
          !(status == 'confirmed' && (day == today || day.isAfter(today))),
  };
}

class _AppointmentsHeaderBar extends StatelessWidget {
  const _AppointmentsHeaderBar({required this.repository});

  final AdminPortalRepository repository;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 640;
      final subtitle = Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text(
            'Staff-safe counseling appointment details, filterable by college.',
            style: TextStyle(
              color: AdminColors.muted,
              fontSize: 14,
              height: 1.35,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AdminColors.surfaceMuted,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: AdminColors.border),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  size: 13,
                  color: AdminColors.muted,
                ),
                SizedBox(width: 4),
                Text(
                  'Operational view',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AdminColors.muted,
                  ),
                ),
              ],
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

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({required this.message, this.isError = false});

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

class _AppointmentsKpiStrip extends StatelessWidget {
  const _AppointmentsKpiStrip({
    required this.metrics,
    required this.activeFilter,
    required this.onSelectFilter,
  });

  final PortalAppointmentMetrics metrics;
  final String activeFilter;
  final ValueChanged<String> onSelectFilter;

  @override
  Widget build(BuildContext context) {
    final cards = [
      (
        filter: 'Today',
        count: metrics.today,
        icon: Icons.today_outlined,
        bg: AdminColors.blueBg,
        fg: AdminColors.blueFg,
      ),
      (
        filter: 'Needs action',
        count: metrics.needsAction,
        icon: Icons.schedule_outlined,
        bg: AdminColors.amberBg,
        fg: AdminColors.amberFg,
      ),
      (
        filter: 'Upcoming',
        count: metrics.upcoming,
        icon: Icons.event_available_outlined,
        bg: AdminColors.violetBg,
        fg: AdminColors.violetFg,
      ),
      (
        filter: 'Completed',
        count: metrics.completed,
        icon: Icons.task_alt_outlined,
        bg: AdminColors.greenBg,
        fg: AdminColors.greenFg,
      ),
      (
        filter: 'Cancelled',
        count: metrics.cancelled,
        icon: Icons.cancel_outlined,
        bg: AdminColors.neutralBg,
        fg: AdminColors.neutralFg,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1040
            ? 5
            : constraints.maxWidth >= 680
                ? 3
                : constraints.maxWidth >= 420
                    ? 2
                    : 1;
        const spacing = AdminSpacing.sm;
        final cardWidth =
            (constraints.maxWidth - (columns - 1) * spacing) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final card in cards)
              _KpiCard(
                key: Key('staff-appointments-kpi-${card.filter}'),
                width: cardWidth,
                label: card.filter,
                value: '${card.count}',
                icon: card.icon,
                iconBg: card.bg,
                iconFg: card.fg,
                selected: activeFilter == card.filter,
                onTap: () => onSelectFilter(card.filter),
              ),
          ],
        );
      },
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    super.key,
    required this.width,
    required this.label,
    required this.value,
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.selected,
    required this.onTap,
  });

  final double width;
  final String label;
  final String value;
  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Material(
      color: selected ? AdminColors.accentFaint : AdminColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? AdminColors.accentStrong : AdminColors.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected ? AdminColors.ink : AdminColors.muted,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: AdminColors.ink,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, color: iconFg, size: 18),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _FilterToolbarCard extends StatelessWidget {
  const _FilterToolbarCard({
    required this.filter,
    required this.metrics,
    required this.totalActiveCount,
    required this.visibleCount,
    required this.searchController,
    required this.selectedCollege,
    required this.collegeIds,
    required this.collegeNames,
    required this.sortAscending,
    required this.hasActiveFilters,
    required this.onSelectFilter,
    required this.onSearchChanged,
    required this.onCollegeChanged,
    required this.onToggleSort,
    required this.onResetFilters,
  });

  final String filter;
  final PortalAppointmentMetrics metrics;
  final int totalActiveCount;
  final int visibleCount;
  final TextEditingController searchController;
  final String selectedCollege;
  final List<String> collegeIds;
  final Map<String, String> collegeNames;
  final bool sortAscending;
  final bool hasActiveFilters;
  final ValueChanged<String> onSelectFilter;
  final VoidCallback onSearchChanged;
  final ValueChanged<String?> onCollegeChanged;
  final VoidCallback onToggleSort;
  final VoidCallback onResetFilters;

  @override
  Widget build(BuildContext context) {
    final searchField = TextField(
      controller: searchController,
      onChanged: (_) => onSearchChanged(),
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search, size: 20),
        labelText: 'Search student or counselor',
        border: const OutlineInputBorder(),
        suffixIcon: searchController.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  searchController.clear();
                  onSearchChanged();
                },
                icon: const Icon(Icons.close, size: 18),
              ),
      ),
    );

    final collegeDropdown = DropdownButtonFormField<String>(
      key: ValueKey('college-$selectedCollege'),
      initialValue: selectedCollege,
      decoration: const InputDecoration(
        prefixIcon: Icon(Icons.school_outlined, size: 19),
        labelText: 'Filter by college',
        border: OutlineInputBorder(),
      ),
      isExpanded: true,
      items: [
        const DropdownMenuItem(
          value: 'all',
          child: Text('All colleges'),
        ),
        for (final id in collegeIds)
          DropdownMenuItem(
            value: id,
            child: Text(
              collegeNames[id] ?? 'College not available',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        const DropdownMenuItem(
          value: 'unassigned',
          child: Text('Unassigned college'),
        ),
      ],
      onChanged: onCollegeChanged,
    );

    final sortButton = OutlinedButton.icon(
      key: const Key('staff-appointments-sort-toggle'),
      onPressed: onToggleSort,
      icon: const Icon(Icons.swap_vert_rounded, size: 18),
      label: Text(sortAscending ? 'Soonest first' : 'Latest first'),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AdminColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdminColors.border),
      ),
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
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in [
                      ('All', totalActiveCount),
                      ('Needs action', metrics.needsAction),
                      ('Today', metrics.today),
                      ('Upcoming', metrics.upcoming),
                      ('Completed', metrics.completed),
                      ('Cancelled', metrics.cancelled),
                    ])
                      ChoiceChip(
                        label: Text('${option.$1} ${option.$2}'),
                        selected: filter == option.$1,
                        onSelected: (_) => onSelectFilter(option.$1),
                      ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AdminColors.canvas,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AdminColors.border),
                      ),
                      child: Text(
                        '$visibleCount ${visibleCount == 1 ? 'appointment' : 'appointments'} shown',
                        style: const TextStyle(
                          color: AdminColors.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (hasActiveFilters)
                      TextButton.icon(
                        key: const Key('staff-appointments-reset-filters'),
                        onPressed: onResetFilters,
                        icon: const Icon(Icons.restart_alt_rounded, size: 17),
                        label: const Text('Reset filters'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 24),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 820) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(flex: 5, child: searchField),
                    const SizedBox(width: 12),
                    Expanded(flex: 4, child: collegeDropdown),
                    const SizedBox(width: 12),
                    sortButton,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  searchField,
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: constraints.maxWidth < 340
                            ? constraints.maxWidth
                            : 320,
                        child: collegeDropdown,
                      ),
                      sortButton,
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class StaffAppointmentTable extends StatelessWidget {
  const StaffAppointmentTable({
    super.key,
    required this.items,
    required this.collegeNames,
    this.activeFilterLabel,
    this.activeCollegeLabel,
    this.emptyMessage,
    this.hasError = false,
    this.onResetFilters,
  });

  final List<AppointmentQueueItem> items;
  final Map<String, String> collegeNames;
  final String? activeFilterLabel;
  final String? activeCollegeLabel;
  final String? emptyMessage;
  final bool hasError;
  final VoidCallback? onResetFilters;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: AdminColors.surface,
      border: Border.all(color: AdminColors.border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (activeFilterLabel != null || activeCollegeLabel != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: const BoxDecoration(
              color: AdminColors.surface,
              border: Border(bottom: BorderSide(color: AdminColors.border)),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (activeFilterLabel != null)
                  Text(
                    activeFilterLabel!,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AdminColors.ink,
                    ),
                  ),
                if (activeCollegeLabel != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AdminColors.accentSoft,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: AdminColors.accentStrong.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.school_outlined,
                          size: 13,
                          color: AdminColors.ink,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            activeCollegeLabel!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AdminColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                headingRowHeight: 48,
                dataRowMinHeight: 58,
                dataRowMaxHeight: 68,
                horizontalMargin: 20,
                columnSpacing: 24,
                columns: const [
                  DataColumn(label: Text('Student')),
                  DataColumn(label: Text('College')),
                  DataColumn(label: Text('Service')),
                  DataColumn(label: Text('Date & time')),
                  DataColumn(label: Text('Assigned counselor')),
                  DataColumn(label: Text('Status')),
                ],
                rows: [
                  for (final item in items) _buildRow(context, item),
                ],
              ),
            ),
          ),
        ),
        if (items.isEmpty && emptyMessage != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
            decoration: const BoxDecoration(
              color: AdminColors.canvas,
              border: Border(top: BorderSide(color: AdminColors.border)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  hasError
                      ? Icons.cloud_off_outlined
                      : Icons.event_note_outlined,
                  size: 28,
                  color: AdminColors.muted,
                ),
                const SizedBox(height: 10),
                Text(
                  emptyMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AdminColors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (onResetFilters != null) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: onResetFilters,
                    icon: const Icon(Icons.restart_alt_rounded, size: 17),
                    label: const Text('Reset filters'),
                  ),
                ],
              ],
            ),
          ),
      ],
    ),
  );

  DataRow _buildRow(BuildContext context, AppointmentQueueItem item) {
    final studentLabel =
        item.studentDisplayName.isEmpty ? 'Student' : item.studentDisplayName;
    final initial = studentLabel.trim().isEmpty
        ? 'S'
        : studentLabel.trim()[0].toUpperCase();
    final isCollegeUnassigned = item.collegeId.isEmpty;
    final resolvedCollege = isCollegeUnassigned
        ? 'Unassigned'
        : (collegeNames[item.collegeId] ?? 'College not available');
    final isCollegeMissing = !isCollegeUnassigned &&
        !collegeNames.containsKey(item.collegeId);
    final counselor = item.assignedCounselor;
    final dateLabel = _formattedDate(item.scheduledAt);
    final timeLabel = item.scheduledTime.trim().isNotEmpty
        ? item.scheduledTime.trim()
        : TimeOfDay.fromDateTime(item.scheduledAt).format(context);

    return DataRow(
      color: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered)) {
          return AdminColors.accentFaint.withValues(alpha: 0.6);
        }
        return null;
      }),
      cells: [
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AdminColors.accentSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  initial,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AdminColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                studentLabel,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AdminColors.ink,
                ),
              ),
            ],
          ),
        ),
        DataCell(
          Text(
            resolvedCollege,
            style: TextStyle(
              color: (isCollegeUnassigned || isCollegeMissing)
                  ? AdminColors.muted
                  : AdminColors.ink,
              fontWeight: (isCollegeUnassigned || isCollegeMissing)
                  ? FontWeight.w500
                  : FontWeight.w600,
            ),
          ),
        ),
        DataCell(
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: AdminColors.blueBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AdminColors.blueBorder.withValues(alpha: 0.55),
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.forum_outlined,
                  size: 13.5,
                  color: AdminColors.blueFg,
                ),
                SizedBox(width: 5),
                Text(
                  'Counseling',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AdminColors.blueFg,
                  ),
                ),
              ],
            ),
          ),
        ),
        DataCell(
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dateLabel,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AdminColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                timeLabel,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AdminColors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.person_outline,
                size: 15,
                color: counselor == null
                    ? AdminColors.muted
                    : AdminColors.accentStrong,
              ),
              const SizedBox(width: 6),
              Text(
                counselor ?? 'Unassigned',
                style: TextStyle(
                  color: counselor == null ? AdminColors.muted : AdminColors.ink,
                  fontStyle:
                      counselor == null ? FontStyle.italic : FontStyle.normal,
                  fontWeight:
                      counselor == null ? FontWeight.w500 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        DataCell(
          AdminStatusBadge.fromStatus(
            domain: AdminStatusDomain.appointment,
            status: item.status.isEmpty ? 'requested' : item.status,
            compact: true,
          ),
        ),
      ],
    );
  }

  String _formattedDate(DateTime day) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[day.month - 1]} ${day.day}, ${day.year}';
  }
}

class _PageFrame extends StatelessWidget {
  const _PageFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(28, 24, 28, 40),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: child,
      ),
    ),
  );
}

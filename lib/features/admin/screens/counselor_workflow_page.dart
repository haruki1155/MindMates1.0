import 'package:flutter/material.dart';

import '../../../models/appointment_model.dart';
import '../../../repositories/admin_portal_repository.dart';
import '../../../repositories/appointment_repository.dart';
import '../../../services/firebase/firebase_error_message.dart';
import '../../counseling/widgets/student_personal_info_sheet.dart';
import '../domain/admin_management_models.dart';
import '../domain/admin_status_presentation.dart';
import '../theme/admin_theme.dart';
import '../widgets/admin_status_badge.dart';
import 'student_case_history_page.dart';

enum CounselorWorkflowMode { cases, followUps }

enum _CasesViewFilter { all, recentCompleted, active, followUpOffered }

enum _CasesSortOrder { mostRecent, oldestFirst, nameAsc }

class CounselorWorkflowPage extends StatefulWidget {
  const CounselorWorkflowPage({
    super.key,
    required this.repository,
    required this.mode,
    required this.onOpenAppointments,
    this.onModeChanged,
    this.studentInfoLoader,
  });

  final StudentPersonalInfoLoader? studentInfoLoader;
  final AdminPortalRepository repository;
  final CounselorWorkflowMode mode;
  final VoidCallback onOpenAppointments;
  final ValueChanged<CounselorWorkflowMode>? onModeChanged;

  @override
  State<CounselorWorkflowPage> createState() => _CounselorWorkflowPageState();
}

class _CounselorWorkflowPageState extends State<CounselorWorkflowPage> {
  late Stream<List<AppointmentModel>> _appointmentsStream;
  late Stream<List<College>> _collegesStream;
  final TextEditingController _searchController = TextEditingController();
  _CasesViewFilter _casesFilter = _CasesViewFilter.all;
  String _selectedCollegeKey = 'all';
  _CasesSortOrder _sortOrder = _CasesSortOrder.mostRecent;

  @override
  void initState() {
    super.initState();
    _appointmentsStream = widget.repository.watchMyAssignedAppointments();
    _collegesStream = _safeCollegesStream(widget.repository);
  }

  @override
  void didUpdateWidget(covariant CounselorWorkflowPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.repository, oldWidget.repository)) {
      _appointmentsStream = widget.repository.watchMyAssignedAppointments();
      _collegesStream = _safeCollegesStream(widget.repository);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Stream<List<College>> _safeCollegesStream(AdminPortalRepository repository) {
    try {
      return repository.watchColleges().handleError((Object _) {});
    } catch (_) {
      return Stream<List<College>>.value(const <College>[]);
    }
  }

  void _resetCaseFilters() {
    _searchController.clear();
    setState(() {
      _casesFilter = _CasesViewFilter.all;
      _selectedCollegeKey = 'all';
      _sortOrder = _CasesSortOrder.mostRecent;
    });
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<AppointmentModel>>(
    stream: _appointmentsStream,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Center(
          child: Text('We could not load your assigned counseling work.'),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final allAppointments = snapshot.data!;
      final appointmentsById = <String, AppointmentModel>{
        for (final item in allAppointments)
          if (item.id.isNotEmpty) item.id: item,
      };
      return StreamBuilder<List<College>>(
        stream: _collegesStream,
        initialData: const <College>[],
        builder: (context, collegeSnapshot) {
          final collegeNames = <String, String>{
            for (final college in collegeSnapshot.data ?? const <College>[])
              college.id.trim(): college.name.trim(),
          };
          final isCasesMode = widget.mode == CounselorWorkflowMode.cases;
          final allCaseRecords = isCasesMode
              ? _cases(allAppointments)
              : const <AppointmentModel>[];
          final collegeOptions = isCasesMode
              ? _buildCollegeOptions(allAppointments, collegeNames)
              : const <MapEntry<String, String>>[];
          final effectiveCollegeKey =
              _selectedCollegeKey == 'all' ||
                  collegeOptions.any((entry) => entry.key == _selectedCollegeKey)
              ? _selectedCollegeKey
              : 'all';
          final query = _searchController.text.trim().toLowerCase();
          final hasActiveCaseFilters =
              isCasesMode &&
              (_casesFilter != _CasesViewFilter.all ||
                  effectiveCollegeKey != 'all' ||
                  query.isNotEmpty ||
                  _sortOrder != _CasesSortOrder.mostRecent);

          final items = isCasesMode
              ? _filteredCases(
                  allAppointments,
                  filter: _casesFilter,
                  collegeKey: effectiveCollegeKey,
                  query: query,
                  sortOrder: _sortOrder,
                  collegeNames: collegeNames,
                )
              : _followUps(allAppointments, appointmentsById: appointmentsById);
          final awaitingClientCount = !isCasesMode
              ? items
                    .where(
                      (item) => resolveFollowUpOfferStatus(
                        item,
                        linkedAppointment: _linkedAppointment(
                          item,
                          appointmentsById,
                        ),
                      ).isAwaitingClientResponse,
                    )
                    .length
              : 0;
          return LayoutBuilder(
            builder: (context, constraints) {
              final horizontalPadding =
                  constraints.maxWidth < 600 ? 16.0 : 28.0;
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  horizontalPadding,
                  horizontalPadding,
                  40,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1320),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isCasesMode
                              ? 'Continue assigned counseling work with privacy-safe student identifiers.'
                              : 'Review actual post-session follow-up offers and bookings.',
                          style: const TextStyle(color: AdminColors.muted),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('Assigned Cases'),
                              selected: isCasesMode,
                              onSelected: widget.onModeChanged == null
                                  ? null
                                  : (_) => widget.onModeChanged!(
                                      CounselorWorkflowMode.cases,
                                    ),
                            ),
                            ChoiceChip(
                              label: const Text('Follow-ups'),
                              selected: !isCasesMode,
                              onSelected: widget.onModeChanged == null
                                  ? null
                                  : (_) => widget.onModeChanged!(
                                      CounselorWorkflowMode.followUps,
                                    ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        _Summary(
                          items: isCasesMode ? allCaseRecords : items,
                          followUps: !isCasesMode,
                          awaitingClientCount: awaitingClientCount,
                        ),
                        if (isCasesMode && allCaseRecords.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          _MyCasesFilterBar(
                            searchController: _searchController,
                            selectedFilter: _casesFilter,
                            selectedCollegeKey: effectiveCollegeKey,
                            collegeOptions: collegeOptions,
                            sortOrder: _sortOrder,
                            visibleCount: items.length,
                            totalCount: allCaseRecords.length,
                            hasActiveFilters: hasActiveCaseFilters,
                            onSearchChanged: () => setState(() {}),
                            onFilterChanged: (next) =>
                                setState(() => _casesFilter = next),
                            onCollegeChanged: (next) => setState(
                              () => _selectedCollegeKey = next ?? 'all',
                            ),
                            onSortChanged: (next) => setState(
                              () =>
                                  _sortOrder = next ?? _CasesSortOrder.mostRecent,
                            ),
                            onClearFilters: _resetCaseFilters,
                          ),
                        ],
                        const SizedBox(height: 18),
                        if (items.isEmpty)
                          isCasesMode && allCaseRecords.isNotEmpty
                              ? _FilteredCasesEmptyState(
                                  onClearFilters: _resetCaseFilters,
                                )
                              : _EmptyState(
                                  followUps: !isCasesMode,
                                  onOpenAppointments: widget.onOpenAppointments,
                                )
                        else
                          ...items.map(
                            (appointment) => _WorkCard(
                              repository: widget.repository,
                              appointment: appointment,
                              followUp: !isCasesMode,
                              linkedAppointment: _linkedAppointment(
                                appointment,
                                appointmentsById,
                              ),
                              collegeLabel: isCasesMode
                                  ? _collegeLabelForAppointment(
                                      appointment,
                                      collegeNames,
                                    )
                                  : null,
                              onOpenAppointments: widget.onOpenAppointments,
                              canViewStudentInfo: widget
                                  .repository
                                  .currentAccessRole
                                  .canAccessClinicalData,
                              studentInfoLoader: widget.studentInfoLoader,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      );
    },
  );

  static String _collegeKeyForAppointment(AppointmentModel item) {
    final collegeId = (item.collegeId ?? '').trim();
    if (collegeId.isNotEmpty) return collegeId;
    final department = (item.department ?? '').trim();
    if (department.isNotEmpty) return 'dept:${department.toLowerCase()}';
    return 'unassigned';
  }

  static String? _collegeLabelForAppointment(
    AppointmentModel item,
    Map<String, String> collegeNames,
  ) {
    final collegeId = (item.collegeId ?? '').trim();
    if (collegeId.isNotEmpty) {
      final catalogName = collegeNames[collegeId];
      if (catalogName != null && catalogName.isNotEmpty) return catalogName;
      final department = (item.department ?? '').trim();
      if (department.isNotEmpty) return department;
      return collegeId;
    }
    final department = (item.department ?? '').trim();
    if (department.isNotEmpty) return department;
    return null;
  }

  static List<MapEntry<String, String>> _buildCollegeOptions(
    List<AppointmentModel> appointments,
    Map<String, String> collegeNames,
  ) {
    final map = <String, String>{};
    for (final item in appointments) {
      if (item.userId.isEmpty) continue;
      final key = _collegeKeyForAppointment(item);
      if (key == 'unassigned') {
        map.putIfAbsent('unassigned', () => 'Unassigned college');
      } else {
        final label = _collegeLabelForAppointment(item, collegeNames) ?? key;
        map.putIfAbsent(key, () => label);
      }
    }
    final entries = map.entries.toList()
      ..sort((a, b) {
        if (a.key == 'unassigned') return 1;
        if (b.key == 'unassigned') return -1;
        return a.value.toLowerCase().compareTo(b.value.toLowerCase());
      });
    return entries;
  }

  static List<AppointmentModel> _filteredCases(
    List<AppointmentModel> allAppointments, {
    required _CasesViewFilter filter,
    required String collegeKey,
    required String query,
    required _CasesSortOrder sortOrder,
    required Map<String, String> collegeNames,
  }) {
    List<AppointmentModel> base;
    switch (filter) {
      case _CasesViewFilter.all:
        base = _cases(allAppointments);
      case _CasesViewFilter.recentCompleted:
        final completed =
            allAppointments
                .where(
                  (item) =>
                      item.userId.isNotEmpty &&
                      item.lifecycleStatus == AppointmentStatus.completed,
                )
                .toList()
              ..sort((a, b) {
                final aStamp = a.completedAt ?? a.scheduledAt;
                final bStamp = b.completedAt ?? b.scheduledAt;
                final byCompleted = bStamp.compareTo(aStamp);
                if (byCompleted != 0) return byCompleted;
                final bySchedule = b.scheduledAt.compareTo(a.scheduledAt);
                if (bySchedule != 0) return bySchedule;
                return a.id.compareTo(b.id);
              });
        final seen = <String>{};
        base = completed.where((item) => seen.add(item.userId)).toList();
      case _CasesViewFilter.active:
        base = _cases(
          allAppointments,
        ).where((item) => item.isActive).toList();
      case _CasesViewFilter.followUpOffered:
        final offered =
            allAppointments
                .where(
                  (item) =>
                      item.userId.isNotEmpty && item.hasAvailableFollowUpOffer,
                )
                .toList()
              ..sort((a, b) {
                final bySchedule = b.scheduledAt.compareTo(a.scheduledAt);
                if (bySchedule != 0) return bySchedule;
                return a.id.compareTo(b.id);
              });
        final seen = <String>{};
        base = offered.where((item) => seen.add(item.userId)).toList();
    }

    final filtered = base.where((item) {
      if (collegeKey != 'all' && _collegeKeyForAppointment(item) != collegeKey) {
        return false;
      }
      if (query.isEmpty) return true;
      final collegeLabel =
          (_collegeLabelForAppointment(item, collegeNames) ?? '').toLowerCase();
      return item.fullName.toLowerCase().contains(query) ||
          collegeLabel.contains(query) ||
          (item.course ?? '').toLowerCase().contains(query) ||
          item.concern.toLowerCase().contains(query) ||
          item.userId.toLowerCase().contains(query);
    }).toList();

    DateTime sortStamp(AppointmentModel item) =>
        filter == _CasesViewFilter.recentCompleted
        ? (item.completedAt ?? item.scheduledAt)
        : item.scheduledAt;

    filtered.sort((a, b) {
      switch (sortOrder) {
        case _CasesSortOrder.mostRecent:
          final byStamp = sortStamp(b).compareTo(sortStamp(a));
          if (byStamp != 0) return byStamp;
          final byCreated = b.createdAt.compareTo(a.createdAt);
          if (byCreated != 0) return byCreated;
          return a.id.compareTo(b.id);
        case _CasesSortOrder.oldestFirst:
          final byStamp = sortStamp(a).compareTo(sortStamp(b));
          if (byStamp != 0) return byStamp;
          return a.id.compareTo(b.id);
        case _CasesSortOrder.nameAsc:
          final byName = a.fullName.trim().toLowerCase().compareTo(
            b.fullName.trim().toLowerCase(),
          );
          if (byName != 0) return byName;
          return sortStamp(b).compareTo(sortStamp(a));
      }
    });
    return filtered;
  }

  static AppointmentModel? _linkedAppointment(
    AppointmentModel item,
    Map<String, AppointmentModel> appointmentsById,
  ) {
    final linkedId = item.followUpAppointmentId?.trim();
    if (linkedId == null || linkedId.isEmpty) return null;
    return appointmentsById[linkedId];
  }

  static const _includedFollowUpStatuses = <String>{
    'offered',
    'booked',
    'completed',
    'declined',
    'cancelled',
    'canceled',
    'expired',
    'no_show',
    'noshow',
  };

  static List<AppointmentModel> _cases(List<AppointmentModel> values) {
    final ordered = values.where((item) => item.userId.isNotEmpty).toList()
      ..sort((a, b) {
        final bySchedule = b.scheduledAt.compareTo(a.scheduledAt);
        if (bySchedule != 0) return bySchedule;
        final byCreated = b.createdAt.compareTo(a.createdAt);
        if (byCreated != 0) return byCreated;
        return a.id.compareTo(b.id);
      });
    final seen = <String>{};
    return ordered.where((item) => seen.add(item.userId)).toList();
  }

  static List<AppointmentModel> _followUps(
    List<AppointmentModel> values, {
    Map<String, AppointmentModel> appointmentsById = const {},
  }) {
    final filtered = values
        .where(
          (item) =>
              item.followUpRecommended &&
              _includedFollowUpStatuses.contains(
                item.followUpStatus.toLowerCase().trim(),
              ),
        )
        .toList();
    int priority(AppointmentModel item) {
      final state = resolveFollowUpOfferStatus(
        item,
        linkedAppointment: _linkedAppointment(item, appointmentsById),
      );
      if (state.isAwaitingClientResponse) return 0;
      if (state.presentation.label == 'Booked') return 1;
      return 2;
    }

    filtered.sort((a, b) {
      final byPriority = priority(a).compareTo(priority(b));
      if (byPriority != 0) return byPriority;
      return a.scheduledAt.compareTo(b.scheduledAt);
    });
    return filtered;
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.items,
    required this.followUps,
    required this.awaitingClientCount,
  });
  final List<AppointmentModel> items;
  final bool followUps;
  final int awaitingClientCount;

  @override
  Widget build(BuildContext context) {
    final metrics = <Widget>[
      _Metric(
        label: followUps ? 'Follow-up records' : 'Assigned cases',
        value: '${items.length}',
      ),
      if (followUps)
        _Metric(
          label: 'Awaiting client response',
          value: '$awaitingClientCount',
          highlighted: awaitingClientCount > 0,
        ),
      const _Metric(label: 'Privacy scope', value: 'Assigned only'),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 640) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < metrics.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                metrics[i],
              ],
            ],
          );
        }
        return Row(
          children: [
            for (var i = 0; i < metrics.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(child: metrics[i]),
            ],
          ],
        );
      },
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    this.highlighted = false,
  });
  final String label, value;
  final bool highlighted;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: highlighted
          ? AdminColors.amberBg.withValues(alpha: 0.45)
          : AdminColors.surface,
      border: Border.all(
        color: highlighted ? AdminColors.amberBorder : AdminColors.border,
        width: highlighted ? 1.5 : 1,
      ),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: highlighted ? AdminColors.amberFg : AdminColors.muted,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w900,
            color: highlighted ? AdminColors.amberFg : AdminColors.ink,
          ),
        ),
      ],
    ),
  );
}

class _WorkCard extends StatelessWidget {
  const _WorkCard({
    required this.repository,
    required this.appointment,
    required this.followUp,
    this.linkedAppointment,
    this.collegeLabel,
    required this.onOpenAppointments,
    required this.canViewStudentInfo,
    this.studentInfoLoader,
  });
  final AdminPortalRepository repository;
  final AppointmentModel appointment;
  final bool followUp;
  final AppointmentModel? linkedAppointment;
  final String? collegeLabel;
  final VoidCallback onOpenAppointments;
  final bool canViewStudentInfo;
  final StudentPersonalInfoLoader? studentInfoLoader;
  @override
  Widget build(BuildContext context) {
    final id = appointment.userId;
    final suffix = id.length > 4 ? id.substring(id.length - 4) : id;
    final recordedName = appointment.fullName.trim();
    final displayName = recordedName.isEmpty
        ? 'Student ••••$suffix'
        : recordedName;
    final followUpState = followUp
        ? resolveFollowUpOfferStatus(
            appointment,
            linkedAppointment: linkedAppointment,
          )
        : null;
    final caseStatusPresentation = !followUp
        ? resolveAdminStatus(AdminStatusDomain.appointment, appointment.status)
        : null;
    final isPendingOffer = followUpState?.isAwaitingClientResponse ?? false;
    final offerNote = (appointment.followUpMessage ?? '').trim();
    final hasBookedFollowUp =
        (appointment.followUpAppointmentId ?? '').trim().isNotEmpty;
    final hasActiveOffer =
        appointment.followUpRecommended &&
        appointment.followUpStatus.toLowerCase().trim() == 'offered' &&
        !hasBookedFollowUp;
    final canOfferFollowUp =
        canViewStudentInfo &&
        appointment.lifecycleStatus == AppointmentStatus.completed &&
        !hasBookedFollowUp;
    final suggestedAt = appointment.followUpSuggestedAt;
    final suggestedTimeLabel =
        (appointment.followUpSuggestedTime ?? '').trim().isNotEmpty
        ? appointment.followUpSuggestedTime!.trim()
        : suggestedAt == null
        ? ''
        : _time(suggestedAt);
    final scheduleLine =
        '${_date(appointment.scheduledAt)} · ${appointment.scheduledTime.isEmpty ? _time(appointment.scheduledAt) : appointment.scheduledTime}'
        '${!followUp && appointment.lifecycleStatus == AppointmentStatus.completed && appointment.completedAt != null ? ' · Completed ${_date(appointment.completedAt!)}' : ''}';
    final cleanCollege = (collegeLabel ?? '').trim();
    final cleanCourse = (appointment.course ?? '').trim();

    final avatar = CircleAvatar(
      backgroundColor: isPendingOffer
          ? AdminColors.amberBg
          : AdminColors.accentSoft,
      foregroundColor: isPendingOffer ? AdminColors.amberFg : AdminColors.ink,
      child: Text(
        displayName.substring(0, 1).toUpperCase(),
        style: TextStyle(
          fontSize: 14,
          fontWeight: isPendingOffer ? FontWeight.w800 : FontWeight.w600,
          color: isPendingOffer ? AdminColors.amberFg : AdminColors.ink,
        ),
      ),
    );

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (followUpState != null)
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                displayName,
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              AdminStatusBadge(
                presentation: followUpState.presentation,
                compact: true,
              ),
            ],
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                displayName,
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              if (caseStatusPresentation != null)
                AdminStatusBadge(
                  presentation: caseStatusPresentation,
                  compact: true,
                ),
            ],
          ),
        const SizedBox(height: 5),
        Text(
          scheduleLine,
          style: const TextStyle(color: AdminColors.muted),
        ),
        const SizedBox(height: 4),
        if (followUpState != null) ...[
          Text(
            followUpState.supportingText,
            style: TextStyle(
              color: isPendingOffer ? AdminColors.amberFg : AdminColors.muted,
              fontSize: 13,
              height: 1.35,
              fontWeight: isPendingOffer ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
          if (suggestedAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'Suggested follow-up: ${_date(suggestedAt)} · $suggestedTimeLabel PHT',
              style: const TextStyle(
                color: AdminColors.ink,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ],
          if (isPendingOffer && offerNote.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Offer note: $offerNote',
              style: const TextStyle(
                color: AdminColors.ink,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
          ],
        ] else ...[
          if (cleanCollege.isNotEmpty || cleanCourse.isNotEmpty)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.school_outlined,
                  size: 14,
                  color: AdminColors.muted,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    [
                      if (cleanCollege.isNotEmpty) cleanCollege,
                      if (cleanCourse.isNotEmpty &&
                          cleanCourse.toLowerCase() !=
                              cleanCollege.toLowerCase())
                        cleanCourse,
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AdminColors.muted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            )
          else
            const Text(
              'Assigned counseling case',
              style: TextStyle(color: AdminColors.muted, fontSize: 12),
            ),
          if (hasActiveOffer && suggestedAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'Suggested follow-up: ${_date(suggestedAt)} · $suggestedTimeLabel PHT',
              style: const TextStyle(
                color: AdminColors.amberFg,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ],
        ],
      ],
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isPendingOffer
            ? AdminColors.amberBg.withValues(alpha: 0.28)
            : AdminColors.surface,
        border: Border.all(
          color: isPendingOffer ? AdminColors.amberBorder : AdminColors.border,
          width: isPendingOffer ? 1.5 : 1,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 680;
          final actions = Wrap(
            alignment: isCompact ? WrapAlignment.start : WrapAlignment.end,
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ViewStudentInformationButton(
                userId: appointment.userId,
                canView: canViewStudentInfo,
                loader: studentInfoLoader,
              ),
              if (id.isNotEmpty && canOpenStudentCaseHistory(repository))
                StudentCaseHistoryButton(
                  repository: repository,
                  studentId: id,
                  studentName: displayName,
                ),
              if (canOfferFollowUp)
                OutlinedButton.icon(
                  onPressed: () => _showOfferFollowUpDialog(
                    context,
                    repository: repository,
                    appointment: appointment,
                    studentDisplayName: displayName,
                  ),
                  icon: const Icon(Icons.event_available_outlined, size: 17),
                  label: Text(
                    hasActiveOffer ? 'Edit follow-up' : 'Offer follow-up',
                  ),
                ),
              TextButton(
                onPressed: onOpenAppointments,
                child: const Text('Open appointment'),
              ),
            ],
          );
          if (isCompact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    avatar,
                    const SizedBox(width: 12),
                    Expanded(child: details),
                  ],
                ),
                const SizedBox(height: 10),
                actions,
              ],
            );
          }
          return Row(
            children: [
              avatar,
              const SizedBox(width: 14),
              Expanded(flex: 3, child: details),
              const SizedBox(width: 12),
              Flexible(flex: 2, child: actions),
            ],
          );
        },
      ),
    );
  }
}

class _MyCasesFilterBar extends StatelessWidget {
  const _MyCasesFilterBar({
    required this.searchController,
    required this.selectedFilter,
    required this.selectedCollegeKey,
    required this.collegeOptions,
    required this.sortOrder,
    required this.visibleCount,
    required this.totalCount,
    required this.hasActiveFilters,
    required this.onSearchChanged,
    required this.onFilterChanged,
    required this.onCollegeChanged,
    required this.onSortChanged,
    required this.onClearFilters,
  });

  final TextEditingController searchController;
  final _CasesViewFilter selectedFilter;
  final String selectedCollegeKey;
  final List<MapEntry<String, String>> collegeOptions;
  final _CasesSortOrder sortOrder;
  final int visibleCount;
  final int totalCount;
  final bool hasActiveFilters;
  final VoidCallback onSearchChanged;
  final ValueChanged<_CasesViewFilter> onFilterChanged;
  final ValueChanged<String?> onCollegeChanged;
  final ValueChanged<_CasesSortOrder?> onSortChanged;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('my-cases-filter-bar'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AdminColors.surface,
        border: Border.all(color: AdminColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 780;
          final searchField = TextField(
            key: const ValueKey('my-cases-search-field'),
            controller: searchController,
            onChanged: (_) => onSearchChanged(),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Search student, course, or college...',
              prefixIcon: const Icon(Icons.search, size: 19),
              suffixIcon: searchController.text.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        searchController.clear();
                        onSearchChanged();
                      },
                    )
                  : null,
              border: const OutlineInputBorder(),
            ),
          );
          final collegeDropdown = DropdownButtonFormField<String>(
            key: ValueKey('my-cases-college-$selectedCollegeKey'),
            initialValue: selectedCollegeKey,
            isExpanded: true,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'College',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem(
                value: 'all',
                child: Text('All colleges', overflow: TextOverflow.ellipsis),
              ),
              for (final entry in collegeOptions)
                DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.value, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: onCollegeChanged,
          );
          final sortDropdown = DropdownButtonFormField<_CasesSortOrder>(
            key: ValueKey('my-cases-sort-${sortOrder.name}'),
            initialValue: sortOrder,
            isExpanded: true,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Sort by',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(
                value: _CasesSortOrder.mostRecent,
                child: Text('Most recent', overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem(
                value: _CasesSortOrder.oldestFirst,
                child: Text('Oldest first', overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem(
                value: _CasesSortOrder.nameAsc,
                child: Text('Name (A–Z)', overflow: TextOverflow.ellipsis),
              ),
            ],
            onChanged: onSortChanged,
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isWide)
                Row(
                  children: [
                    Expanded(flex: 3, child: searchField),
                    const SizedBox(width: 12),
                    Expanded(flex: 2, child: collegeDropdown),
                    const SizedBox(width: 12),
                    SizedBox(width: 190, child: sortDropdown),
                  ],
                )
              else ...[
                searchField,
                const SizedBox(height: 10),
                collegeDropdown,
                const SizedBox(height: 10),
                sortDropdown,
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    key: const ValueKey('my-cases-filter-all'),
                    label: const Text('All cases'),
                    selected: selectedFilter == _CasesViewFilter.all,
                    onSelected: (_) => onFilterChanged(_CasesViewFilter.all),
                  ),
                  ChoiceChip(
                    key: const ValueKey('my-cases-filter-recent-completed'),
                    label: const Text('Recent completed'),
                    selected:
                        selectedFilter == _CasesViewFilter.recentCompleted,
                    onSelected: (_) =>
                        onFilterChanged(_CasesViewFilter.recentCompleted),
                  ),
                  ChoiceChip(
                    key: const ValueKey('my-cases-filter-active'),
                    label: const Text('Active / Upcoming'),
                    selected: selectedFilter == _CasesViewFilter.active,
                    onSelected: (_) => onFilterChanged(_CasesViewFilter.active),
                  ),
                  ChoiceChip(
                    key: const ValueKey('my-cases-filter-followup'),
                    label: const Text('Follow-up offered'),
                    selected:
                        selectedFilter == _CasesViewFilter.followUpOffered,
                    onSelected: (_) =>
                        onFilterChanged(_CasesViewFilter.followUpOffered),
                  ),
                  if (hasActiveFilters) ...[
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Text(
                        'Showing $visibleCount of $totalCount cases',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AdminColors.muted,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      key: const ValueKey('my-cases-clear-filters'),
                      onPressed: onClearFilters,
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 17),
                      label: const Text('Clear filters'),
                    ),
                  ],
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FilteredCasesEmptyState extends StatelessWidget {
  const _FilteredCasesEmptyState({required this.onClearFilters});

  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(28),
    decoration: BoxDecoration(
      color: AdminColors.surface,
      border: Border.all(color: AdminColors.border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'No matching cases',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 6),
        const Text(
          'No assigned cases match your current search or filter settings.',
          style: TextStyle(color: AdminColors.muted),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: onClearFilters,
          icon: const Icon(Icons.filter_alt_off_outlined, size: 17),
          label: const Text('Clear filters'),
        ),
      ],
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.followUps,
    required this.onOpenAppointments,
  });
  final bool followUps;
  final VoidCallback onOpenAppointments;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(28),
    decoration: BoxDecoration(
      color: AdminColors.surface,
      border: Border.all(color: AdminColors.border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          followUps
              ? 'No follow-ups due'
              : 'No cases in your assigned colleges',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 6),
        Text(
          followUps
              ? "You're up to date with your assigned follow-up work."
              : 'No counseling cases were found for your assigned colleges.',
          style: const TextStyle(color: AdminColors.muted),
        ),
        const SizedBox(height: 14),
        OutlinedButton(
          onPressed: onOpenAppointments,
          child: const Text('View appointments'),
        ),
      ],
    ),
  );
}

Future<void> _showOfferFollowUpDialog(
  BuildContext context, {
  required AdminPortalRepository repository,
  required AppointmentModel appointment,
  required String studentDisplayName,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _OfferFollowUpDialog(
      repository: repository,
      appointment: appointment,
      studentDisplayName: studentDisplayName,
    ),
  );
}

class _OfferFollowUpDialog extends StatefulWidget {
  const _OfferFollowUpDialog({
    required this.repository,
    required this.appointment,
    required this.studentDisplayName,
  });

  final AdminPortalRepository repository;
  final AppointmentModel appointment;
  final String studentDisplayName;

  @override
  State<_OfferFollowUpDialog> createState() => _OfferFollowUpDialogState();
}

class _OfferFollowUpDialogState extends State<_OfferFollowUpDialog> {
  late final TextEditingController _messageController;
  late final TextEditingController _exceptionReasonController;
  DateTime? _selectedDate;
  List<AppointmentSlot> _availableSlots = const [];
  AppointmentSlot? _selectedSlot;
  bool _loadingSlots = false;
  bool _submitting = false;
  String? _slotsNotice;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _messageController = TextEditingController(
      text: (widget.appointment.followUpMessage ?? '').trim(),
    );
    _exceptionReasonController = TextEditingController();
    final existingSuggested = widget.appointment.followUpSuggestedAt;
    if (existingSuggested != null && existingSuggested.isAfter(DateTime.now())) {
      final manilaSuggested = existingSuggested.toUtc().add(
        const Duration(hours: 8),
      );
      _selectedDate = DateTime(
        manilaSuggested.year,
        manilaSuggested.month,
        manilaSuggested.day,
      );
      _loadSlotsForDate(_selectedDate!, preferredStart: existingSuggested);
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    _exceptionReasonController.dispose();
    super.dispose();
  }

  DateTime _manilaToday() {
    final manilaNow = DateTime.now().toUtc().add(const Duration(hours: 8));
    return DateTime(manilaNow.year, manilaNow.month, manilaNow.day);
  }

  DateTime _nextWeekday(DateTime date) {
    var candidate = date.add(const Duration(days: 1));
    while (candidate.weekday == DateTime.saturday ||
        candidate.weekday == DateTime.sunday) {
      candidate = candidate.add(const Duration(days: 1));
    }
    return candidate;
  }

  Future<void> _loadSlotsForDate(
    DateTime picked, {
    DateTime? preferredStart,
  }) async {
    setState(() {
      _selectedDate = picked;
      _selectedSlot = null;
      _availableSlots = const [];
      _slotsNotice = null;
      _validationError = null;
      _loadingSlots = true;
    });
    try {
      final slots = await widget.repository.getAvailableAppointmentSlots(picked);
      if (!mounted) return;
      AppointmentSlot? matched;
      if (preferredStart != null) {
        for (final slot in slots) {
          if (slot.start.millisecondsSinceEpoch ==
              preferredStart.millisecondsSinceEpoch) {
            matched = slot;
            break;
          }
        }
      }
      setState(() {
        _availableSlots = slots;
        _selectedSlot = matched;
        _loadingSlots = false;
        _slotsNotice = slots.isEmpty
            ? 'No available appointment times for this date.'
            : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingSlots = false;
        _slotsNotice = 'Unable to load available appointment times.';
      });
    }
  }

  Future<void> _pickDate() async {
    final today = _manilaToday();
    final initial = _selectedDate != null && !_selectedDate!.isBefore(today)
        ? _selectedDate!
        : _nextWeekday(today);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    await _loadSlotsForDate(picked);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final message = _messageController.text.trim();
    if (_selectedDate == null || _selectedSlot == null) {
      setState(() {
        _validationError =
            'Choose a suggested follow-up date and available time slot.';
      });
      return;
    }
    if (message.isEmpty) {
      setState(() {
        _validationError = 'Enter a client follow-up message.';
      });
      return;
    }
    setState(() {
      _submitting = true;
      _validationError = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final exceptionReason = widget.repository.isSuperAdmin
        ? _exceptionReasonController.text.trim()
        : '';
    try {
      await widget.repository.offerFollowUp(
        appointmentId: widget.appointment.id,
        followUpMessage: message,
        followUpSuggestedAt: _selectedSlot!.start,
        exceptionReason: exceptionReason.isEmpty ? null : exceptionReason,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Follow-up offer sent with suggested date and time.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            FirebaseErrorMessage.describe(
              error,
              fallback: 'Unable to send this follow-up offer right now.',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit =
        widget.appointment.followUpRecommended &&
        widget.appointment.followUpStatus.toLowerCase().trim() == 'offered';
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(isEdit ? 'Edit follow-up offer' : 'Offer follow-up session'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.studentDisplayName} · ${_date(widget.appointment.scheduledAt)}',
                style: const TextStyle(
                  color: AdminColors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Suggested follow-up schedule (PHT)',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _submitting ? null : _pickDate,
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: Text(
                      _selectedDate == null
                          ? 'Select date'
                          : _date(_selectedDate!),
                    ),
                  ),
                  SizedBox(
                    width: 240,
                    child: DropdownButtonFormField<AppointmentSlot>(
                      key: ValueKey(
                        '${_selectedDate?.toIso8601String()}_${_selectedSlot?.start.millisecondsSinceEpoch}',
                      ),
                      initialValue: _selectedSlot,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Suggested time',
                      ),
                      hint: Text(
                        _selectedDate == null
                            ? 'Select a date first'
                            : _loadingSlots
                            ? 'Loading available times...'
                            : 'Select a time',
                        overflow: TextOverflow.ellipsis,
                      ),
                      items: _availableSlots
                          .map(
                            (slot) => DropdownMenuItem<AppointmentSlot>(
                              value: slot,
                              child: Text(slot.label),
                            ),
                          )
                          .toList(),
                      onChanged: _submitting || _loadingSlots
                          ? null
                          : (slot) => setState(() {
                              _selectedSlot = slot;
                              _validationError = null;
                            }),
                    ),
                  ),
                ],
              ),
              if (_slotsNotice != null) ...[
                const SizedBox(height: 8),
                Text(
                  _slotsNotice!,
                  style: const TextStyle(
                    color: AdminColors.amberFg,
                    fontSize: 12.5,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              TextField(
                controller: _messageController,
                enabled: !_submitting,
                minLines: 2,
                maxLines: 5,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'Client message',
                  hintText:
                      'Share why a follow-up is recommended and any preparation notes.',
                ),
                onChanged: (_) {
                  if (_validationError != null) {
                    setState(() => _validationError = null);
                  }
                },
              ),
              if (widget.repository.isSuperAdmin) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _exceptionReasonController,
                  enabled: !_submitting,
                  maxLength: 300,
                  decoration: const InputDecoration(
                    labelText: 'Super-admin exception reason (if required)',
                  ),
                ),
              ],
              if (_validationError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _validationError!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: Text(
            _submitting
                ? 'Sending...'
                : isEdit
                ? 'Update follow-up'
                : 'Send follow-up offer',
          ),
        ),
      ],
    );
  }
}

String _date(DateTime value) =>
    '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
String _time(DateTime value) =>
    '${value.hour == 0
        ? 12
        : value.hour > 12
        ? value.hour - 12
        : value.hour}:${value.minute.toString().padLeft(2, '0')} ${value.hour >= 12 ? 'PM' : 'AM'}';

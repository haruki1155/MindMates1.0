import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/utils/student_identity_formatter.dart';
import '../../../models/profile_roles.dart';
import '../../../repositories/admin_portal_repository.dart';
import '../domain/admin_status_presentation.dart';
import '../domain/report_generation_models.dart';
import '../screens/student_case_history_page.dart';
import '../theme/admin_theme.dart';
import 'emotional_activity_ai_brief_panel.dart';

const List<(String key, String label)> _allCanonicalMoods = <(String, String)>[
  ('great', 'Great'),
  ('excited', 'Excited'),
  ('okay', 'Okay'),
  ('tired', 'Tired'),
  ('stressed', 'Stressed'),
  ('sad', 'Sad'),
  ('angry', 'Angry'),
];

/// Censors a student's name for privacy on Emotional Activity logs by keeping
/// only the first character of each word followed by `***`.
///
/// Mirrors server-side `censorStudentName` and is idempotent so already-masked
/// names remain unchanged.
String censorEmotionalStudentName(String raw) {
  final trimmed = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (trimmed.isEmpty || trimmed.toLowerCase() == 'student') return 'Student';
  final withoutEmailDomain = trimmed.contains('@')
      ? trimmed.split('@').first.trim()
      : trimmed;
  if (withoutEmailDomain.isEmpty ||
      !RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(withoutEmailDomain)) {
    return 'Student';
  }
  return withoutEmailDomain.replaceAllMapped(
    RegExp(r"([\p{L}\p{N}])[\p{L}\p{N}'*.]*", unicode: true),
    (match) => '${match.group(1)}***',
  );
}

String _formatManilaTimestamp(DateTime instant) {
  final manila = instant.toUtc().add(const Duration(hours: 8));
  const months = <String>[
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
  final hour12 = manila.hour % 12 == 0 ? 12 : manila.hour % 12;
  final amPm = manila.hour >= 12 ? 'PM' : 'AM';
  final minute = manila.minute.toString().padLeft(2, '0');
  return '${months[manila.month - 1]} ${manila.day}, ${manila.year} $hour12:$minute $amPm';
}

// Aligned 1-to-1 with LogMoodScreen (_moodChoices in log_mood_screen.dart).
const Map<String, Color> _moodColors = <String, Color>{
  'great': Color(0xFF5D9440),
  'excited': Color(0xFFD18E19),
  'okay': Color(0xFF4C86B5),
  'tired': Color(0xFF7B6AA8),
  'stressed': Color(0xFFD9693B),
  'sad': Color(0xFF4C6E91),
  'angry': Color(0xFFC84646),
  'positive': Color(0xFF5D9440),
  'neutral': Color(0xFF7B6AA8),
  'strained': Color(0xFFD95842),
  'supported': Color(0xFF5D9440),
  'mostly_supported': Color(0xFF4C86B5),
  'needs_attention': Color(0xFFD18E19),
  'support_may_help': Color(0xFFC84646),
  'manual': Color(0xFF4C86B5),
  'expression_assisted': Color(0xFF7B6AA8),
};

const _cardDecoration = BoxDecoration(
  color: AdminColors.surface,
  borderRadius: BorderRadius.all(Radius.circular(14)),
  border: Border.fromBorderSide(BorderSide(color: AdminColors.border)),
);

String _formatPercent(double value) {
  final safe = value.isFinite ? value : 0.0;
  final rounded = safe.roundToDouble() == safe
      ? safe.toStringAsFixed(0)
      : safe.toStringAsFixed(1);
  return '$rounded%';
}

String _plural(int count, String singular, [String? plural]) =>
    '$count ${count == 1 ? singular : (plural ?? '${singular}s')}';

Color _colorForKey(String key, int index) {
  final found = _moodColors[key];
  if (found != null) return found;
  const fallback = <Color>[
    AdminColors.blueFg,
    AdminColors.accentStrong,
    AdminColors.greenFg,
    AdminColors.violetFg,
    AdminColors.amberFg,
    AdminColors.redFg,
  ];
  return fallback[index % fallback.length];
}

({Color background, Color foreground, Color border}) adminTonePalette(
  AdminSemanticTone tone,
) {
  final p = AdminStatusPresentation.fromTone(
    tone: tone,
    label: '',
    icon: Icons.circle,
  );
  return (
    background: p.backgroundColor,
    foreground: p.foregroundColor,
    border: p.borderColor,
  );
}

/// Redesigned Emotional Activity analytics view for Admins and Counselors.
///
/// Replaces `Suppressed (n < 10)` walls and developer jargon with transparent
/// live fetched counts, a plain-English "How Emotional Activity Works" guide,
/// a Monday-Saturday (excluding Sunday) student Negative Mood Emotional Log,
/// and responsive 2-column visual breakdowns.
class EmotionalActivityReportView extends StatefulWidget {
  const EmotionalActivityReportView({
    super.key,
    required this.report,
    required this.chartType,
    required this.repository,
    this.userCategory = 'all',
    this.department = 'all',
    this.program = 'all',
    this.emotionalSource = 'all',
    this.periodLabel,
    this.dateRange,
    this.onRefresh,
  });

  final AdminReportAnalytics report;
  final ReportChartType chartType;
  final AdminPortalRepository repository;
  final String userCategory;
  final String department;
  final String program;
  final String emotionalSource;
  final String? periodLabel;
  final DateTimeRange? dateRange;
  final VoidCallback? onRefresh;

  @override
  State<EmotionalActivityReportView> createState() =>
      _EmotionalActivityReportViewState();
}

class _EmotionalActivityReportViewState
    extends State<EmotionalActivityReportView> {
  bool _showMoodStatesChart = true;
  bool _showHowItWorks = true;
  String? _selectedWeekKey;
  String _tierFilter = 'all';
  String _searchQuery = '';
  bool _showAllStudents = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedWeekKey = widget.report.emotionalActivity.defaultStudentLogWeekKey;
  }

  @override
  void didUpdateWidget(covariant EmotionalActivityReportView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final groups = widget.report.emotionalActivity.weeklyStudentLogs;
    final hasSelected = groups.any((g) => g.weekKey == _selectedWeekKey);
    if (!hasSelected) {
      _selectedWeekKey =
          widget.report.emotionalActivity.defaultStudentLogWeekKey ??
          (groups.isNotEmpty ? groups.first.weekKey : null);
      _showAllStudents = false;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final emotional = report.emotionalActivity;
    final summary = emotional.dataSummary;
    final elevated = emotional.elevatedUsersSummary;
    final isCounselor =
        widget.repository.currentAccessRole == AccessRole.counselor;

    final header = _ReportHeader(
      schoolYear: report.population.schoolYear,
      dateRangeLabel: emotional.dateRangeLabel,
      sourceScopeLabel: emotional.sourceScopeLabel,
      userScopeLabel: report.userScopeLabel,
      departmentScopeLabel: report.appointmentDepartmentScopeLabel,
      summary: summary,
      showHowItWorks: _showHowItWorks,
      onToggleGuide: () => setState(() => _showHowItWorks = !_showHowItWorks),
      onRefresh: widget.onRefresh,
    );

    if (emotional.suppressed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const SizedBox(height: 14),
          if (_showHowItWorks) ...[
            _HowEmotionalActivityWorksCard(
              summary: summary,
              isCounselor: isCounselor,
            ),
            const SizedBox(height: 16),
          ],
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: _cardDecoration,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      color: AdminColors.accentStrong,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Privacy protection active',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  emotional.suppressionReason ??
                      'Data is currently restricted by an active privacy rule.',
                  style: const TextStyle(color: AdminColors.muted),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (emotional.isEmpty || !emotional.isReady) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const SizedBox(height: 14),
          if (_showHowItWorks) ...[
            _HowEmotionalActivityWorksCard(
              summary: summary,
              isCounselor: isCounselor,
            ),
            const SizedBox(height: 16),
          ],
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(26),
            decoration: _cardDecoration,
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.inbox_outlined,
                      size: 22,
                      color: AdminColors.muted,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'No emotional activity records found for the selected filters.',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AdminColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 8),
                Text(
                  'Try broadening the academic year, reporting period, college/program, or data source. Records appear automatically as students log moods or complete well-being assessments in the MindMate app.',
                  style: TextStyle(color: AdminColors.muted, height: 1.45),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final moodBuckets = emotional.moodBreakdown
        .where((b) => !b.suppressed && b.percentage != null)
        .toList(growable: false);
    final groupBuckets = emotional.valenceBreakdown
        .where((b) => !b.suppressed && b.percentage != null)
        .toList(growable: false);
    final canToggleChartMode =
        moodBuckets.isNotEmpty && groupBuckets.isNotEmpty;
    final displayingMoodChart =
        (_showMoodStatesChart && moodBuckets.isNotEmpty) ||
        groupBuckets.isEmpty;
    final activeChartBuckets = displayingMoodChart ? moodBuckets : groupBuckets;
    final chartTotalRecords = displayingMoodChart
        ? (summary.moodCheckInCount > 0
              ? summary.moodCheckInCount
              : moodBuckets.fold<int>(0, (s, b) => s + b.eventCount))
        : (summary.totalRecords > 0
              ? summary.totalRecords
              : groupBuckets.fold<int>(0, (s, b) => s + b.eventCount));

    final selectedWeekGroup = emotional.weeklyStudentLogs
        .where((g) => g.weekKey == _selectedWeekKey)
        .firstOrNull ??
        (emotional.weeklyStudentLogs.isNotEmpty
            ? emotional.weeklyStudentLogs.first
            : null);

    final hasLegacySuppression =
        summary.isLegacyBackendPayload &&
        summary.totalRecords == 0 &&
        (emotional.valenceBreakdown.any((b) => b.suppressed) ||
            emotional.moodBreakdown.any((b) => b.suppressed));

    final loggedMoodKeys = emotional.moodBreakdown.map((b) => b.key).toSet();
    final unloggedMoodLabels = _allCanonicalMoods
        .where((m) => !loggedMoodKeys.contains(m.$1))
        .map((m) => m.$2)
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        const SizedBox(height: 14),
        if (hasLegacySuppression) ...[
          Container(
            key: const Key('emotional_legacy_backend_notice'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: AdminColors.amberBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AdminColors.amberBorder),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.cloud_sync_outlined,
                  size: 18,
                  color: AdminColors.amberFg,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Cloud Function update pending: this portal is receiving a legacy suppressed payload from Firebase Functions. Deploy the updated getReportAnalytics function to enable live unsuppressed counts, full mood breakdown, and the Mon–Sat student negative mood log.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AdminColors.amberFg,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (_showHowItWorks) ...[
          _HowEmotionalActivityWorksCard(
            summary: summary,
            isCounselor: isCounselor,
          ),
          const SizedBox(height: 16),
        ],
        if (summary.isSmallSample) ...[
          _SmallSampleNoticeBanner(summary: summary),
          const SizedBox(height: 16),
        ],
        _KpiSummaryRow(
          report: report,
          emotional: emotional,
          summary: summary,
          elevated: elevated,
        ),
        const SizedBox(height: 18),
        _WeeklyStudentNegativeMoodPanel(
          groups: emotional.weeklyStudentLogs,
          selectedGroup: selectedWeekGroup,
          elevatedSummary: elevated,
          sundayExcludedCount: summary.sundayExcludedCount,
          sourceScopeKey: emotional.sourceScopeKey,
          tierFilter: _tierFilter,
          searchQuery: _searchQuery,
          searchController: _searchController,
          showAllStudents: _showAllStudents,
          repository: widget.repository,
          onSelectWeek: (weekKey) => setState(() {
            _selectedWeekKey = weekKey;
            _showAllStudents = false;
          }),
          onSelectTier: (tier) => setState(() {
            _tierFilter = tier;
            _showAllStudents = false;
          }),
          onSearchChanged: (value) => setState(() {
            _searchQuery = value;
            _showAllStudents = false;
          }),
          onToggleShowAll: () =>
              setState(() => _showAllStudents = !_showAllStudents),
        ),
        const SizedBox(height: 18),
        EmotionalActivityAiBriefPanel(
          repository: widget.repository,
          report: report,
          userCategory: widget.userCategory,
          department: widget.department,
          program: widget.program,
          emotionalSource: widget.emotionalSource,
          periodLabel: widget.periodLabel,
          dateRange: widget.dateRange,
        ),
        const SizedBox(height: 18),
        if (activeChartBuckets.isNotEmpty) ...[
          _MoodDistributionPanel(
            title: displayingMoodChart
                ? 'Mood Check-in Distribution'
                : 'Emotional Mood Groups',
            subtitle: displayingMoodChart
                ? (summary.moodCheckInCount > 0
                      ? 'All logged MindMate app moods across ${_plural(summary.moodCheckInCount, 'check-in')} from ${_plural(summary.moodParticipantCount, 'user')}'
                      : 'Distribution of logged MindMate app moods')
                : 'Check-ins and assessments grouped into Positive, Low Energy (Tired), and Negative / Strained',
            buckets: activeChartBuckets,
            chartType: widget.chartType,
            totalRecords: chartTotalRecords,
            centerUnitLabel: displayingMoodChart ? 'Check-ins' : 'Records',
            trailing: canToggleChartMode
                ? Wrap(
                    key: const Key('emotional_chart_mode_toggle'),
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('All 7 Moods'),
                        selected: displayingMoodChart,
                        onSelected: (_) =>
                            setState(() => _showMoodStatesChart = true),
                      ),
                      ChoiceChip(
                        label: const Text('Mood Groups'),
                        selected: !displayingMoodChart,
                        onSelected: (_) =>
                            setState(() => _showMoodStatesChart = false),
                      ),
                    ],
                  )
                : null,
          ),
          const SizedBox(height: 18),
        ],
        _ResponsiveTwoColumn(
          left: emotional.moodBreakdown.isNotEmpty
              ? _ProportionBreakdownCard(
                  cardKey: const Key('emotional_mood_breakdown'),
                  title: 'Mood Check-in Breakdown',
                  subtitle:
                      'Exact check-in counts, unique users, and share across all 7 MindMate moods'
                      '${summary.sundayExcludedCount > 0 ? ' (overall totals include ${summary.sundayExcludedCount} Sunday check-in${summary.sundayExcludedCount == 1 ? '' : 's'})' : ''}',
                  buckets: emotional.moodBreakdown,
                  unitSingular: 'check-in',
                  footerNote: unloggedMoodLabels.isNotEmpty
                      ? '0 check-ins in this period: ${unloggedMoodLabels.join(', ')}'
                      : null,
                )
              : null,
          right: _MoodGroupsAndSourcesCard(
            emotional: emotional,
            summary: summary,
          ),
        ),
        if (emotional.weekdayBreakdown.isNotEmpty ||
            emotional.weeklyTrends.isNotEmpty) ...[
          const SizedBox(height: 18),
          _ResponsiveTwoColumn(
            left: emotional.weekdayBreakdown.isNotEmpty
                ? _MonSatWeekdayPanel(
                    weekdays: emotional.weekdayBreakdown,
                    sundayExcludedCount: summary.sundayExcludedCount,
                  )
                : null,
            right: emotional.weeklyTrends.isNotEmpty
                ? _WeeklyMoodTrendPanel(weeks: emotional.weeklyTrends)
                : null,
          ),
        ],
        if (emotional.actionableInsights.isNotEmpty) ...[
          const SizedBox(height: 18),
          _ActionableInsightsPanel(insights: emotional.actionableInsights),
        ],
        if (emotional.elevatedMoodSignals.isNotEmpty) ...[
          const SizedBox(height: 18),
          _CohortShiftWatchlistPanel(signals: emotional.elevatedMoodSignals),
        ],
        if (emotional.periodTrends.isNotEmpty) ...[
          const SizedBox(height: 18),
          _ProportionBreakdownCard(
            cardKey: const Key('emotional_monthly_trend'),
            title: 'Monthly Activity Overview',
            subtitle:
                'How emotional check-ins and assessments are distributed across months in the selected period',
            buckets: emotional.periodTrends,
            unitSingular: 'record',
            useNeutralBar: true,
          ),
        ],
      ],
    );
  }
}

class _ReportHeader extends StatelessWidget {
  const _ReportHeader({
    required this.schoolYear,
    required this.dateRangeLabel,
    required this.sourceScopeLabel,
    required this.userScopeLabel,
    required this.departmentScopeLabel,
    required this.summary,
    required this.showHowItWorks,
    required this.onToggleGuide,
    this.onRefresh,
  });

  final String schoolYear;
  final String dateRangeLabel;
  final String sourceScopeLabel;
  final String userScopeLabel;
  final String departmentScopeLabel;
  final EmotionalActivityDataSummary summary;
  final bool showHowItWorks;
  final VoidCallback onToggleGuide;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Emotional Activity Report · $schoolYear',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (onRefresh != null)
                  OutlinedButton.icon(
                    key: const Key('emotional_refresh_btn'),
                    onPressed: onRefresh,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Refresh live data'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                  ),
                OutlinedButton.icon(
                  key: const Key('emotional_how_it_works_toggle'),
                  onPressed: onToggleGuide,
                  icon: Icon(
                    showHowItWorks
                        ? Icons.visibility_off_outlined
                        : Icons.help_outline_rounded,
                    size: 16,
                  ),
                  label: Text(
                    showHowItWorks
                        ? 'Hide guide'
                        : 'How Emotional Activity works',
                  ),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '$dateRangeLabel · $sourceScopeLabel · $userScopeLabel · $departmentScopeLabel',
          style: const TextStyle(color: AdminColors.muted, fontSize: 13),
        ),
        if (summary.totalRecords > 0 || summary.uniqueParticipants > 0) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _ProvenancePill(
                icon: Icons.storage_outlined,
                label:
                    'Fetched ${_plural(summary.totalRecords, 'live record')} (${_plural(summary.moodCheckInCount, 'mood check-in')}, ${_plural(summary.assessmentCount, 'assessment')})',
              ),
              _ProvenancePill(
                icon: Icons.people_outline_rounded,
                label: '${_plural(summary.uniqueParticipants, 'active user')} in scope',
              ),
              if (summary.lastRecordAt != null)
                _ProvenancePill(
                  icon: Icons.schedule_outlined,
                  label:
                      'Latest log: ${_formatManilaTimestamp(summary.lastRecordAt!)}',
                ),
              const _ProvenancePill(
                icon: Icons.calendar_view_week_outlined,
                label: 'Weekly log: Mon–Sat (Sunday excluded)',
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ProvenancePill extends StatelessWidget {
  const _ProvenancePill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: AdminColors.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AdminColors.border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AdminColors.muted),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AdminColors.ink,
            ),
          ),
        ),
      ],
    ),
  );
}

class _HowEmotionalActivityWorksCard extends StatelessWidget {
  const _HowEmotionalActivityWorksCard({
    required this.summary,
    required this.isCounselor,
  });

  final EmotionalActivityDataSummary summary;
  final bool isCounselor;

  @override
  Widget build(BuildContext context) {
    final moodSource = summary.dataSources
        .where((s) => s.key == 'mood')
        .firstOrNull;
    final assessmentSource = summary.dataSources
        .where((s) => s.key == 'assessment')
        .firstOrNull;

    return Container(
      key: const Key('emotional_how_it_works'),
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AdminColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AdminColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 19,
                color: AdminColors.accentStrong,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'How Emotional Activity Works & What Data Is Fetched',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: AdminColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final threeCols = constraints.maxWidth >= 860;
              final tiles = [
                _GuideTile(
                  icon: Icons.cloud_download_outlined,
                  tone: AdminSemanticTone.blue,
                  title: '1. Live App Data Fetched',
                  body:
                      'Reads live records from the MindMate mobile app matching your active filters—never hardcoded:\n'
                      '• Mood Check-ins (Log your Mood): ${moodSource != null ? '${_plural(moodSource.recordCount, 'log')} from ${_plural(moodSource.userCount, 'user')}' : 'Filtered out'}\n'
                      '• Well-being Assessments (verified): ${assessmentSource != null ? '${_plural(assessmentSource.recordCount, 'result')} from ${_plural(assessmentSource.userCount, 'user')}' : 'Filtered out'}',
                ),
                const _GuideTile(
                  icon: Icons.event_repeat_outlined,
                  tone: AdminSemanticTone.amber,
                  title: '2. Mood Groups & Mon–Sat Weekly Log',
                  body:
                      '• Positive: Great, Excited, Okay\n'
                      '• Low Energy: Tired (shown separately)\n'
                      '• Negative / Strained: Stressed, Sad, Angry\n'
                      'Weekly student tracking runs Monday–Saturday (Sunday excluded). Elevated = 3+ negative days; Watch = 2 days; Logged = 1 day.',
                ),
                _GuideTile(
                  icon: Icons.shield_outlined,
                  tone: AdminSemanticTone.green,
                  title: '3. Privacy & Ethical Use (RA 10173 / RA 11036)',
                  body:
                      '• Student names are censored for privacy, and private journal notes and photos are never fetched or shown.\n'
                      '• ${isCounselor ? 'Your Counselor view is strictly limited to verified students in your assigned colleges.' : 'Super-Admin oversight is read-only across colleges.'}\n'
                      '• Exported PDFs contain aggregate counts only (no student names). Use alerts for caring outreach, not clinical diagnosis.',
                ),
              ];

              if (!threeCols) {
                return Column(
                  children: [
                    for (var i = 0; i < tiles.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      tiles[i],
                    ],
                  ],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: tiles[0]),
                    const SizedBox(width: 12),
                    Expanded(child: tiles[1]),
                    const SizedBox(width: 12),
                    Expanded(child: tiles[2]),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _GuideTile extends StatelessWidget {
  const _GuideTile({
    required this.icon,
    required this.tone,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final AdminSemanticTone tone;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final palette = adminTonePalette(tone);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.canvas.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(icon, size: 15, color: palette.foreground),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AdminColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: const TextStyle(
              fontSize: 12.2,
              color: AdminColors.muted,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _SmallSampleNoticeBanner extends StatelessWidget {
  const _SmallSampleNoticeBanner({required this.summary});

  final EmotionalActivityDataSummary summary;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('emotional_small_sample_notice'),
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    decoration: BoxDecoration(
      color: AdminColors.amberBg,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AdminColors.amberBorder),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.analytics_outlined,
          size: 18,
          color: AdminColors.amberFg,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Small group notice: Currently showing live data from ${_plural(summary.uniqueParticipants, 'active app user')} (fewer than ${summary.smallSampleThreshold}). Exact record and user counts are shown alongside every percentage so you can interpret small-group trends clearly.',
            style: const TextStyle(
              fontSize: 12.5,
              color: AdminColors.amberFg,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
        ),
      ],
    ),
  );
}

class _KpiSummaryRow extends StatelessWidget {
  const _KpiSummaryRow({
    required this.report,
    required this.emotional,
    required this.summary,
    required this.elevated,
  });

  final AdminReportAnalytics report;
  final EmotionalActivityReport emotional;
  final EmotionalActivityDataSummary summary;
  final EmotionalActivityElevatedSummary elevated;

  @override
  Widget build(BuildContext context) {
    final engagement = emotional.moodEngagement;

    // Card 1: Active Participants (exact count + population reach)
    final activeUsersValue = summary.uniqueParticipants > 0
        ? _plural(summary.uniqueParticipants, 'user')
        : emotional.participationRate != null
        ? _formatPercent(emotional.participationRate!)
        : emotional.appUserCohortShare != null
        ? _formatPercent(emotional.appUserCohortShare!)
        : '0 users';
    final reachNote = emotional.participationRate != null
        ? '${_formatPercent(emotional.participationRate!)} of ${report.population.schoolYear} population'
        : emotional.appUserCohortShare != null
        ? '${_formatPercent(emotional.appUserCohortShare!)} of scoped app users'
        : 'Active users within selected filters';
    final activeUsersNote = summary.uniqueParticipants > 0
        ? '${_plural(summary.moodParticipantCount, 'mood logger')} · ${_plural(summary.assessmentParticipantCount, 'assessment')} · $reachNote'
        : reachNote;

    // Card 2: Most Common Mood (plain English + avg score)
    final topMoodValue = emotional.dominantMoodLabel != null
        ? '${emotional.dominantMoodLabel!}'
              '${emotional.dominantMoodShare != null ? ' (${_formatPercent(emotional.dominantMoodShare!)})' : ''}'
        : (emotional.dominantValenceLabel ?? 'No mood logged');
    final topMoodNote = engagement?.averageMoodLevel != null
        ? 'Avg mood ${engagement!.averageMoodLevel!.toStringAsFixed(2)} / 5.0'
              '${engagement.avgCheckInsPerParticipant != null ? ' · ${engagement.avgCheckInsPerParticipant!.toStringAsFixed(1)} check-ins/user' : ''}'
        : (emotional.dominantValenceLabel ?? 'Based on active data sources');

    // Card 3: Elevated Negative Mood (Mon–Sat)
    final elevatedTone = elevated.elevatedStudentCount > 0
        ? AdminSemanticTone.red
        : elevated.watchStudentCount > 0
        ? AdminSemanticTone.amber
        : AdminSemanticTone.green;
    final elevatedBadge = elevated.elevatedStudentCount > 0
        ? 'Needs check-in'
        : elevated.watchStudentCount > 0
        ? 'Watch'
        : 'All clear';
    final elevatedValue = _plural(elevated.elevatedStudentCount, 'student');
    final elevatedNote = elevated.activeWeekLabel != null
        ? '3+ neg. days Mon–Sat · ${elevated.watchStudentCount} Watch · ${elevated.activeWeekLabel}'
        : '3+ negative days Mon–Sat (Sunday excluded)';

    // Card 4: Live Records Fetched (replaces static hardcoded Privacy Guard card!)
    final totalRecords = summary.totalRecords > 0
        ? summary.totalRecords
        : emotional.valenceBreakdown.fold<int>(0, (s, b) => s + b.eventCount);
    final recordsValue = totalRecords > 0
        ? _plural(totalRecords, 'record')
        : emotional.sourceScopeLabel;
    final recordsNote = summary.totalRecords > 0
        ? '${summary.moodCheckInCount} mood check-ins'
              '${emotional.moodCheckInShare != null ? ' (${_formatPercent(emotional.moodCheckInShare!)})' : ''}'
              ' · ${summary.assessmentCount} assessments'
              '${emotional.assessmentShare != null ? ' (${_formatPercent(emotional.assessmentShare!)})' : ''}'
        : emotional.sourceScopeLabel;

    final cards = [
      _KpiCardData(
        label: 'Active participants',
        value: activeUsersValue,
        note: activeUsersNote,
        icon: Icons.groups_outlined,
        tone: AdminSemanticTone.blue,
        badge: 'Live users',
      ),
      _KpiCardData(
        label: 'Most common mood',
        value: topMoodValue,
        note: topMoodNote,
        icon: Icons.mood_outlined,
        tone: AdminSemanticTone.violet,
        badge: 'Top mood',
      ),
      _KpiCardData(
        label: 'Elevated negative mood',
        value: elevatedValue,
        note: elevatedNote,
        icon: Icons.volunteer_activism_outlined,
        tone: elevatedTone,
        badge: elevatedBadge,
      ),
      _KpiCardData(
        label: 'Data fetched',
        value: recordsValue,
        note: recordsNote,
        icon: Icons.fact_check_outlined,
        tone: AdminSemanticTone.green,
        badge: 'Sources',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 980
            ? 4
            : constraints.maxWidth >= 560
            ? 2
            : 1;
        final width = (constraints.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final card in cards)
              SizedBox(width: width, child: _KpiCard(data: card)),
          ],
        );
      },
    );
  }
}

class _KpiCardData {
  const _KpiCardData({
    required this.label,
    required this.value,
    required this.note,
    required this.icon,
    required this.tone,
    required this.badge,
  });

  final String label;
  final String value;
  final String note;
  final IconData icon;
  final AdminSemanticTone tone;
  final String badge;
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.data});

  final _KpiCardData data;

  @override
  Widget build(BuildContext context) {
    final palette = adminTonePalette(data.tone);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AdminColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(data.icon, size: 16, color: palette.foreground),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  data.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AdminColors.muted,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: palette.border.withValues(alpha: 0.65),
                  ),
                ),
                child: Text(
                  data.badge,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: palette.foreground,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            data.value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w900,
              color: AdminColors.ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            data.note,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: AdminColors.muted,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _WeeklyStudentNegativeMoodPanel extends StatelessWidget {
  const _WeeklyStudentNegativeMoodPanel({
    required this.groups,
    required this.selectedGroup,
    required this.elevatedSummary,
    required this.sundayExcludedCount,
    required this.sourceScopeKey,
    required this.tierFilter,
    required this.searchQuery,
    required this.searchController,
    required this.showAllStudents,
    required this.repository,
    required this.onSelectWeek,
    required this.onSelectTier,
    required this.onSearchChanged,
    required this.onToggleShowAll,
  });

  final List<EmotionalActivityWeeklyStudentGroup> groups;
  final EmotionalActivityWeeklyStudentGroup? selectedGroup;
  final EmotionalActivityElevatedSummary elevatedSummary;
  final int sundayExcludedCount;
  final String sourceScopeKey;
  final String tierFilter;
  final String searchQuery;
  final TextEditingController searchController;
  final bool showAllStudents;
  final AdminPortalRepository repository;
  final ValueChanged<String> onSelectWeek;
  final ValueChanged<String> onSelectTier;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onToggleShowAll;

  @override
  Widget build(BuildContext context) {
    final isCounselor = repository.currentAccessRole == AccessRole.counselor;
    final canOpenHistory = canOpenStudentCaseHistory(repository);
    final selectedIndex = selectedGroup == null
        ? -1
        : groups.indexWhere((g) => g.weekKey == selectedGroup!.weekKey);
    // Groups are ordered newest-first, so index + 1 is older (prev) and index - 1 is newer (next).
    final hasPrevWeek = selectedIndex >= 0 && selectedIndex + 1 < groups.length;
    final hasNextWeek = selectedIndex > 0;

    final allStudents = selectedGroup?.students ?? const [];
    final normalizedQuery = searchQuery.trim().toLowerCase();
    final filteredStudents = allStudents.where((student) {
      if (tierFilter != 'all' && student.elevationTier != tierFilter) {
        return false;
      }
      if (normalizedQuery.isEmpty) return true;
      final censoredName = censorEmotionalStudentName(student.displayName);
      return censoredName.toLowerCase().contains(normalizedQuery) ||
          (student.studentNumber?.toLowerCase().contains(normalizedQuery) ??
              false) ||
          student.college.toLowerCase().contains(normalizedQuery) ||
          student.program.toLowerCase().contains(normalizedQuery);
    }).toList(growable: false);

    final visibleStudents = showAllStudents
        ? filteredStudents
        : filteredStudents.take(12).toList(growable: false);

    return Container(
      key: const Key('emotional_weekly_student_log'),
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AdminColors.redBg,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Icon(
                      Icons.monitor_heart_outlined,
                      size: 19,
                      color: AdminColors.redFg,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Flexible(
                    child: Text(
                      'Weekly Negative Mood Log (Mon–Sat)',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: AdminColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isCounselor ? AdminColors.blueBg : AdminColors.neutralBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isCounselor
                        ? AdminColors.blueBorder
                        : AdminColors.neutralBorder,
                  ),
                ),
                child: Text(
                  isCounselor
                      ? 'Assigned colleges only'
                      : 'All colleges · Read-only oversight',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: isCounselor
                        ? AdminColors.blueFg
                        : AdminColors.neutralFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Highlights students who logged negative moods (Stressed, Sad, or Angry) via the MindMate app during a Monday–Saturday school week (Sunday excluded). Tired is tracked separately as Low Energy.',
            style: TextStyle(
              color: AdminColors.muted,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          if (sourceScopeKey == 'assessment')
            _EmptyLogNotice(
              icon: Icons.filter_alt_outlined,
              tone: AdminSemanticTone.blue,
              title: 'Switch data source to include Mood check-ins',
              body:
                  'You are currently filtering by Well-being Assessments only. Select "All sources" or "Mood check-ins" above to view the Monday–Saturday Negative Mood Log.',
            )
          else if (selectedGroup == null || allStudents.isEmpty)
            _EmptyLogNotice(
              icon: Icons.check_circle_outline_rounded,
              tone: AdminSemanticTone.green,
              title: 'No negative moods logged during Monday–Saturday weeks',
              body:
                  'No students in your access scope logged Stressed, Sad, or Angry during Monday–Saturday school weeks in the selected reporting period.',
            )
          else ...[
            // Week selector + search bar
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 760;
                final weekControls = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: const Key('emotional_prev_week_btn'),
                      tooltip: 'Previous Mon–Sat week',
                      onPressed: hasPrevWeek
                          ? () => onSelectWeek(groups[selectedIndex + 1].weekKey)
                          : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                      visualDensity: VisualDensity.compact,
                    ),
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('emo-log-week-${selectedGroup!.weekKey}'),
                          initialValue: selectedGroup!.weekKey,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'School week (Mon–Sat)',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                          items: [
                            for (final group in groups)
                              DropdownMenuItem(
                                value: group.weekKey,
                                child: Text(
                                  '${group.weekLabel} (${_plural(group.totalStudents, 'user')})',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                          ],
                          onChanged: (value) {
                            if (value != null) onSelectWeek(value);
                          },
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('emotional_next_week_btn'),
                      tooltip: 'Next Mon–Sat week',
                      onPressed: hasNextWeek
                          ? () => onSelectWeek(groups[selectedIndex - 1].weekKey)
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                );

                final searchBox = SizedBox(
                  width: wide ? 290 : double.infinity,
                  child: TextField(
                    key: const Key('emotional_student_search'),
                    controller: searchController,
                    onChanged: onSearchChanged,
                    decoration: InputDecoration(
                      hintText: 'Search student no., college, program...',
                      prefixIcon: const Icon(Icons.search, size: 18),
                      suffixIcon: searchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close, size: 16),
                              onPressed: () {
                                searchController.clear();
                                onSearchChanged('');
                              },
                            )
                          : null,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                );

                if (!wide) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      weekControls,
                      const SizedBox(height: 10),
                      searchBox,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: weekControls),
                    const SizedBox(width: 12),
                    searchBox,
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            // Priority highlight banner
            if (selectedGroup!.elevatedCount > 0)
              _PriorityCalloutBanner(
                tone: AdminSemanticTone.red,
                icon: Icons.priority_high_rounded,
                text:
                    '${_plural(selectedGroup!.elevatedCount, 'student')} logged negative moods (Stressed, Sad, or Angry) on 3 or more days during ${selectedGroup!.weekLabel}. Prioritize a supportive counselor check-in.',
              )
            else if (selectedGroup!.watchCount > 0)
              _PriorityCalloutBanner(
                tone: AdminSemanticTone.amber,
                icon: Icons.visibility_outlined,
                text:
                    '${_plural(selectedGroup!.watchCount, 'student')} logged negative moods on 2 days during ${selectedGroup!.weekLabel} (Watch). None reached the 3+ day Elevated threshold this week.',
              )
            else
              _PriorityCalloutBanner(
                tone: AdminSemanticTone.neutral,
                icon: Icons.info_outline_rounded,
                text:
                    '${_plural(selectedGroup!.loggedCount, 'student')} logged a single negative-mood day during ${selectedGroup!.weekLabel}. No sustained multi-day elevations detected.',
              ),
            const SizedBox(height: 12),
            // Tier filter chips
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _TierFilterChip(
                  chipKey: const Key('emotional_tier_all'),
                  label: 'All (${selectedGroup!.totalStudents})',
                  selected: tierFilter == 'all',
                  onTap: () => onSelectTier('all'),
                ),
                _TierFilterChip(
                  chipKey: const Key('emotional_tier_elevated'),
                  label: 'Elevated · 3+ days (${selectedGroup!.elevatedCount})',
                  selected: tierFilter == 'elevated',
                  tone: AdminSemanticTone.red,
                  onTap: () => onSelectTier('elevated'),
                ),
                _TierFilterChip(
                  chipKey: const Key('emotional_tier_watch'),
                  label: 'Watch · 2 days (${selectedGroup!.watchCount})',
                  selected: tierFilter == 'watch',
                  tone: AdminSemanticTone.amber,
                  onTap: () => onSelectTier('watch'),
                ),
                _TierFilterChip(
                  chipKey: const Key('emotional_tier_logged'),
                  label: 'Logged · 1 day (${selectedGroup!.loggedCount})',
                  selected: tierFilter == 'logged',
                  tone: AdminSemanticTone.neutral,
                  onTap: () => onSelectTier('logged'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (visibleStudents.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AdminColors.canvas,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AdminColors.border),
                ),
                child: const Text(
                  'No students matched the selected tier or search query for this week.',
                  style: TextStyle(color: AdminColors.muted, fontSize: 13),
                ),
              )
            else ...[
              for (var i = 0; i < visibleStudents.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _StudentWeeklyLogCard(
                  student: visibleStudents[i],
                  repository: repository,
                  canOpenHistory: canOpenHistory,
                ),
              ],
              if (filteredStudents.length > 12) ...[
                const SizedBox(height: 12),
                Center(
                  child: OutlinedButton(
                    onPressed: onToggleShowAll,
                    child: Text(
                      showAllStudents
                          ? 'Show fewer'
                          : 'Show all ${filteredStudents.length} students',
                    ),
                  ),
                ),
              ],
            ],
          ],
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.privacy_tip_outlined,
                size: 14,
                color: AdminColors.muted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Student names are censored for privacy. Early-warning support indicator only — not a clinical diagnosis. Private journal notes and photos are never displayed.'
                  '${sundayExcludedCount > 0 ? ' ${_plural(sundayExcludedCount, 'Sunday mood check-in')} excluded from Monday–Saturday weekly logs.' : ''}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AdminColors.muted,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyLogNotice extends StatelessWidget {
  const _EmptyLogNotice({
    required this.icon,
    required this.tone,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final AdminSemanticTone tone;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final palette = adminTonePalette(tone);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.background.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border.withValues(alpha: 0.7)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: palette.foreground),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: palette.foreground,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  body,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AdminColors.ink,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PriorityCalloutBanner extends StatelessWidget {
  const _PriorityCalloutBanner({
    required this.tone,
    required this.icon,
    required this.text,
  });

  final AdminSemanticTone tone;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = adminTonePalette(tone);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border.withValues(alpha: 0.7)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: palette.foreground),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: palette.foreground,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TierFilterChip extends StatelessWidget {
  const _TierFilterChip({
    this.chipKey,
    required this.label,
    required this.selected,
    required this.onTap,
    this.tone,
  });

  final Key? chipKey;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final AdminSemanticTone? tone;

  @override
  Widget build(BuildContext context) {
    final palette = tone != null ? adminTonePalette(tone!) : null;
    return ChoiceChip(
      key: chipKey,
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: selected
              ? (palette?.foreground ?? AdminColors.ink)
              : AdminColors.muted,
        ),
      ),
      selected: selected,
      selectedColor: palette?.background ?? AdminColors.accentSoft,
      side: BorderSide(
        color: selected
            ? (palette?.border ?? AdminColors.accentStrong)
            : AdminColors.border,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _StudentWeeklyLogCard extends StatelessWidget {
  const _StudentWeeklyLogCard({
    required this.student,
    required this.repository,
    required this.canOpenHistory,
  });

  final EmotionalActivityStudentWeeklyLog student;
  final AdminPortalRepository repository;
  final bool canOpenHistory;

  @override
  Widget build(BuildContext context) {
    final tierTone = student.isElevated
        ? AdminSemanticTone.red
        : student.isWatch
        ? AdminSemanticTone.amber
        : AdminSemanticTone.neutral;
    final palette = adminTonePalette(tierTone);
    final tierLabel = student.isElevated
        ? 'Elevated · ${student.negativeDaysCount} days'
        : student.isWatch
        ? 'Watch · ${student.negativeDaysCount} days'
        : 'Logged · 1 day';

    final censoredName = censorEmotionalStudentName(student.displayName);
    final identifierLine = formatStudentIdentifier(
      studentNumber: student.studentNumber,
      fallback: '',
    );
    final metaParts = <String>[
      if (identifierLine.isNotEmpty) identifierLine,
      if (student.college != 'Not specified') student.college,
      if (student.program != 'Not specified') student.program,
      if (student.yearLevel != 'Not specified') student.yearLevel,
    ];

    final negSummaryParts = <String>[
      if (student.stressedCount > 0) 'Stressed ×${student.stressedCount}',
      if (student.sadCount > 0) 'Sad ×${student.sadCount}',
      if (student.angryCount > 0) 'Angry ×${student.angryCount}',
    ];

    return Container(
      key: Key('emotional_student_row_${student.userId}'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: AdminColors.surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: student.isElevated
              ? AdminColors.redBorder.withValues(alpha: 0.75)
              : student.isWatch
              ? AdminColors.amberBorder.withValues(alpha: 0.7)
              : AdminColors.border,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: palette.border, width: 4)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 720;
                final identityColumn = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: palette.background,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: palette.border),
                          ),
                          child: Text(
                            tierLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: palette.foreground,
                            ),
                          ),
                        ),
                        Text(
                          censoredName,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AdminColors.ink,
                          ),
                        ),
                        if (student.hasStrainedAssessment &&
                            student.latestAssessmentBandLabel != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AdminColors.violetBg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: AdminColors.violetBorder,
                              ),
                            ),
                            child: Text(
                              'Assessment: ${student.latestAssessmentBandLabel}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: AdminColors.violetFg,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (metaParts.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        metaParts.join(' · '),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AdminColors.muted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final part in negSummaryParts)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AdminColors.redBg.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              part,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AdminColors.redFg,
                              ),
                            ),
                          ),
                        Text(
                          '${student.negativeDaysCount} of 6 school days negative · Avg ${student.averageMoodLevel.toStringAsFixed(1)}/5',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AdminColors.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                );

                final stripAndAction = Column(
                  crossAxisAlignment: wide
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _MonSatDayStrip(days: student.dailyStrip),
                    if (canOpenHistory && student.userId.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      StudentCaseHistoryButton(
                        repository: repository,
                        studentId: student.userId,
                        studentName: censoredName,
                      ),
                    ],
                  ],
                );

                if (!wide) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      identityColumn,
                      const SizedBox(height: 12),
                      stripAndAction,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: identityColumn),
                    const SizedBox(width: 16),
                    stripAndAction,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _MonSatDayStrip extends StatelessWidget {
  const _MonSatDayStrip({required this.days});

  final List<EmotionalActivityDayCell> days;

  static String _shortMoodLabel(String? key, String? label) => switch (key) {
    'stressed' => 'Stress',
    'sad' => 'Sad',
    'angry' => 'Angry',
    'tired' => 'Tired',
    'great' => 'Great',
    'excited' => 'Excit.',
    'okay' => 'Okay',
    _ => label ?? '—',
  };

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final day in days)
          Builder(
            builder: (context) {
              final Color bg;
              final Color border;
              final Color fg;
              if (!day.hasLog) {
                bg = AdminColors.canvas;
                border = AdminColors.border;
                fg = AdminColors.muted;
              } else if (day.hasNegative) {
                bg = AdminColors.redBg;
                border = AdminColors.redBorder;
                fg = AdminColors.redFg;
              } else if (day.dominantMoodKey == 'tired') {
                bg = AdminColors.violetBg;
                border = AdminColors.violetBorder;
                fg = AdminColors.violetFg;
              } else {
                bg = AdminColors.greenBg;
                border = AdminColors.greenBorder;
                fg = AdminColors.greenFg;
              }

              final tooltipText = !day.hasLog
                  ? '${day.dayLabel} (${day.dateKey}): No check-in'
                  : '${day.dayLabel} (${day.dateKey}): ${day.dominantMoodLabel ?? 'Logged'} · ${_plural(day.checkInCount, 'check-in')}'
                        '${day.negativeCount > 0 ? ' (${day.negativeCount} negative)' : ''}';

              return Tooltip(
                message: tooltipText,
                child: Container(
                  width: 54,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: border),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        day.dayLabel,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: fg,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        day.hasLog
                            ? _shortMoodLabel(
                                day.dominantMoodKey,
                                day.dominantMoodLabel,
                              )
                            : '—',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _MoodDistributionPanel extends StatelessWidget {
  const _MoodDistributionPanel({
    required this.title,
    required this.subtitle,
    required this.buckets,
    required this.chartType,
    required this.totalRecords,
    required this.centerUnitLabel,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final List<EmotionalActivityBucket> buckets;
  final ReportChartType chartType;
  final int totalRecords;
  final String centerUnitLabel;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('emotional_mood_distribution'),
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: AdminColors.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AdminColors.muted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 22),
          if (chartType == ReportChartType.pie)
            _FullDonutChart(
              buckets: buckets,
              totalRecords: totalRecords,
              centerUnitLabel: centerUnitLabel,
            )
          else
            _BucketBarList(buckets: buckets, unitSingular: 'log'),
        ],
      ),
    );
  }
}

class _FullDonutChart extends StatelessWidget {
  const _FullDonutChart({
    required this.buckets,
    required this.totalRecords,
    required this.centerUnitLabel,
  });

  final List<EmotionalActivityBucket> buckets;
  final int totalRecords;
  final String centerUnitLabel;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final donut = SizedBox(
          width: 228,
          height: 228,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size(228, 228),
                painter: _EmotionalDonutPainter(buckets),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    totalRecords > 0 ? '$totalRecords' : '100%',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: AdminColors.ink,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    totalRecords > 0 ? centerUnitLabel : 'Total share',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AdminColors.muted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

        final legend = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < buckets.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        color: _colorForKey(buckets[i].key, i),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            buckets[i].label,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: AdminColors.ink,
                            ),
                          ),
                          if (buckets[i].eventCount > 0)
                            Text(
                              '${_plural(buckets[i].eventCount, 'log')} · ${_plural(buckets[i].userCount, 'user')}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AdminColors.muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      _formatPercent(buckets[i].percentage ?? 0),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                        color: AdminColors.ink,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );

        if (constraints.maxWidth < 640) {
          return Column(children: [donut, const SizedBox(height: 18), legend]);
        }
        return Row(
          children: [
            Expanded(flex: 4, child: Center(child: donut)),
            const SizedBox(width: 24),
            Expanded(flex: 6, child: legend),
          ],
        );
      },
    );
  }
}

class _EmotionalDonutPainter extends CustomPainter {
  const _EmotionalDonutPainter(this.buckets);

  final List<EmotionalActivityBucket> buckets;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(28);
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 36
      ..color = AdminColors.surfaceMuted;
    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);

    final totalPct = buckets.fold<double>(
      0,
      (sum, item) => sum + (item.percentage ?? 0).clamp(0.0, 100.0),
    );
    if (totalPct <= 0) return;

    var start = -math.pi / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 36;
    for (var i = 0; i < buckets.length; i++) {
      final value = (buckets[i].percentage ?? 0).clamp(0.0, 100.0);
      if (value <= 0) continue;
      final sweep = math.pi * 2 * (value / totalPct);
      paint.color = _colorForKey(buckets[i].key, i);
      canvas.drawArc(rect, start, sweep, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _EmotionalDonutPainter oldDelegate) =>
      oldDelegate.buckets != buckets;
}

class _BucketBarList extends StatelessWidget {
  const _BucketBarList({
    required this.buckets,
    required this.unitSingular,
    this.useNeutralBar = false,
  });

  final List<EmotionalActivityBucket> buckets;
  final String unitSingular;
  final bool useNeutralBar;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < buckets.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          Builder(
            builder: (context) {
              final bucket = buckets[i];
              final pct = (bucket.percentage ?? 0).clamp(0.0, 100.0);
              final barColor = useNeutralBar
                  ? const Color(0xFF4C86B5)
                  : _colorForKey(bucket.key, i);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (!useNeutralBar) ...[
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: barColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              bucket.label,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: AdminColors.ink,
                              ),
                            ),
                            if (bucket.eventCount > 0)
                              Text(
                                '${_plural(bucket.eventCount, unitSingular)} · ${_plural(bucket.userCount, 'user')}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AdminColors.muted,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 48,
                        child: Text(
                          _formatPercent(pct),
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                            color: AdminColors.ink,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: pct / 100,
                      minHeight: 10,
                      color: barColor,
                      backgroundColor: AdminColors.surfaceMuted,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class _ProportionBreakdownCard extends StatelessWidget {
  const _ProportionBreakdownCard({
    this.cardKey,
    required this.title,
    required this.subtitle,
    required this.buckets,
    required this.unitSingular,
    this.useNeutralBar = false,
    this.footerNote,
  });

  final Key? cardKey;
  final String title;
  final String subtitle;
  final List<EmotionalActivityBucket> buckets;
  final String unitSingular;
  final bool useNeutralBar;
  final String? footerNote;

  @override
  Widget build(BuildContext context) => Container(
    key: cardKey,
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: _cardDecoration,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: AdminColors.ink,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: const TextStyle(color: AdminColors.muted, fontSize: 12),
        ),
        const SizedBox(height: 16),
        _BucketBarList(
          buckets: buckets,
          unitSingular: unitSingular,
          useNeutralBar: useNeutralBar,
        ),
        if (footerNote != null && footerNote!.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            footerNote!,
            style: const TextStyle(
              fontSize: 11.5,
              color: AdminColors.muted,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ],
    ),
  );
}

class _MoodGroupsAndSourcesCard extends StatelessWidget {
  const _MoodGroupsAndSourcesCard({
    required this.emotional,
    required this.summary,
  });

  final EmotionalActivityReport emotional;
  final EmotionalActivityDataSummary summary;

  @override
  Widget build(BuildContext context) {
    final engagement = emotional.moodEngagement;
    return Container(
      key: const Key('emotional_groups_and_sources'),
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Emotional Mood Groups',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: AdminColors.ink,
            ),
          ),
          const SizedBox(height: 3),
          const Text(
            'Overall balance across Positive, Low Energy (Tired), and Negative / Strained entries',
            style: TextStyle(color: AdminColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 16),
          if (emotional.valenceBreakdown.isNotEmpty)
            _BucketBarList(
              buckets: emotional.valenceBreakdown,
              unitSingular: 'record',
            )
          else
            const Text(
              'No mood group data available.',
              style: TextStyle(color: AdminColors.muted, fontSize: 13),
            ),
          if (emotional.assessmentBreakdown.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1),
            ),
            const Text(
              'Well-being Assessment Breakdown',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: AdminColors.ink,
              ),
            ),
            const SizedBox(height: 10),
            _BucketBarList(
              buckets: emotional.assessmentBreakdown,
              unitSingular: 'result',
            ),
          ],
          if (engagement != null &&
              engagement.entryMethodBreakdown.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1),
            ),
            const Text(
              'How Students Logged Moods',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: AdminColors.ink,
              ),
            ),
            const SizedBox(height: 10),
            _BucketBarList(
              buckets: engagement.entryMethodBreakdown,
              unitSingular: 'log',
            ),
          ],
        ],
      ),
    );
  }
}

class _ResponsiveTwoColumn extends StatelessWidget {
  const _ResponsiveTwoColumn({this.left, this.right});

  final Widget? left;
  final Widget? right;

  @override
  Widget build(BuildContext context) {
    if (left == null && right == null) return const SizedBox.shrink();
    if (left == null) return right!;
    if (right == null) return left!;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 900) {
          return Column(children: [left!, const SizedBox(height: 18), right!]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left!),
            const SizedBox(width: 18),
            Expanded(child: right!),
          ],
        );
      },
    );
  }
}

class _MonSatWeekdayPanel extends StatelessWidget {
  const _MonSatWeekdayPanel({
    required this.weekdays,
    required this.sundayExcludedCount,
  });

  final List<EmotionalActivityWeekdayBucket> weekdays;
  final int sundayExcludedCount;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('emotional_weekday_pattern'),
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: _cardDecoration,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Monday–Saturday Pattern (Sunday Excluded)',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: AdminColors.ink,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          'Shows which school days carry the highest check-in volume and negative mood share.'
          '${sundayExcludedCount > 0 ? ' ($sundayExcludedCount Sunday check-in${sundayExcludedCount == 1 ? '' : 's'} excluded)' : ''}',
          style: const TextStyle(color: AdminColors.muted, fontSize: 12),
        ),
        const SizedBox(height: 16),
        for (final day in weekdays)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 38,
                      child: Text(
                        day.label,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: AdminColors.ink,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: LinearProgressIndicator(
                          value: (day.activityShare ?? 0).clamp(0.0, 100.0) /
                              100,
                          minHeight: 11,
                          color: (day.strainedShare ?? 0) >= 35
                              ? const Color(0xFFD95842)
                              : const Color(0xFF4C86B5),
                          backgroundColor: AdminColors.surfaceMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 44,
                      child: Text(
                        day.eventCount > 0
                            ? _formatPercent(day.activityShare ?? 0)
                            : '0%',
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AdminColors.ink,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.only(left: 38),
                  child: Text(
                    day.eventCount == 0
                        ? 'No check-ins logged'
                        : [
                            _plural(day.eventCount, 'log'),
                            if (day.strainedShare != null)
                              '${_formatPercent(day.strainedShare!)} negative',
                            if (day.dominantMoodLabel != null)
                              'Top: ${day.dominantMoodLabel}',
                          ].join(' · '),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: (day.strainedShare ?? 0) >= 35
                          ? AdminColors.redFg
                          : AdminColors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _WeeklyMoodTrendPanel extends StatelessWidget {
  const _WeeklyMoodTrendPanel({required this.weeks});

  final List<EmotionalActivityWeeklyTrend> weeks;

  static double _groupPct(EmotionalActivityWeeklyTrend week, String key) {
    final found = week.valenceBreakdown
        .where((b) => b.key == key && b.percentage != null)
        .firstOrNull;
    return found?.percentage ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final recentWeeks = weeks.length > 8
        ? weeks.sublist(weeks.length - 8)
        : weeks;
    return Container(
      key: const Key('emotional_weekly_trends'),
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Weekly Emotional Trend (Mon–Sat Weeks)',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: AdminColors.ink,
            ),
          ),
          const SizedBox(height: 3),
          const Text(
            'Green = Positive · Violet = Low Energy (Tired) · Coral = Negative (Stressed, Sad, Angry)',
            style: TextStyle(color: AdminColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < recentWeeks.length; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            Builder(
              builder: (context) {
                final week = recentWeeks[i];
                final pos = _groupPct(week, 'positive');
                final neu = _groupPct(week, 'neutral');
                final str = _groupPct(week, 'strained');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          week.label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: AdminColors.ink,
                          ),
                        ),
                        if (week.eventCount > 0)
                          Text(
                            '${_plural(week.eventCount, 'log')} · ${_plural(week.userCount, 'user')}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AdminColors.muted,
                            ),
                          ),
                        if (week.dominantMoodLabel != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AdminColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Top: ${week.dominantMoodLabel}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AdminColors.ink,
                              ),
                            ),
                          ),
                        if (week.averageMoodLevel != null)
                          Text(
                            'Avg ${week.averageMoodLevel!.toStringAsFixed(1)}/5',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AdminColors.muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if (week.strainedShare != null)
                          Text(
                            '${_formatPercent(week.strainedShare!)} negative',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: week.strainedShare! >= 35
                                  ? AdminColors.redFg
                                  : AdminColors.muted,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _StackedMoodBar(
                      positive: pos,
                      neutral: neu,
                      strained: str,
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _StackedMoodBar extends StatelessWidget {
  const _StackedMoodBar({
    required this.positive,
    required this.neutral,
    required this.strained,
  });

  final double positive;
  final double neutral;
  final double strained;

  @override
  Widget build(BuildContext context) {
    final total = positive + neutral + strained;
    if (total <= 0) {
      return Container(
        height: 11,
        decoration: BoxDecoration(
          color: AdminColors.surfaceMuted,
          borderRadius: BorderRadius.circular(6),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 11,
        child: Row(
          children: [
            if (positive > 0)
              Expanded(
                flex: (positive * 10).round().clamp(1, 1000),
                child: const ColoredBox(color: Color(0xFF5D9440)),
              ),
            if (neutral > 0)
              Expanded(
                flex: (neutral * 10).round().clamp(1, 1000),
                child: const ColoredBox(color: Color(0xFF7B6AA8)),
              ),
            if (strained > 0)
              Expanded(
                flex: (strained * 10).round().clamp(1, 1000),
                child: const ColoredBox(color: Color(0xFFD95842)),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActionableInsightsPanel extends StatelessWidget {
  const _ActionableInsightsPanel({required this.insights});

  final List<String> insights;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('emotional_actionable_insights'),
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: AdminColors.accentFaint,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AdminColors.accent.withValues(alpha: 0.7)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(
              Icons.lightbulb_outline_rounded,
              size: 19,
              color: AdminColors.accentStrong,
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'PACC Key Takeaways',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: AdminColors.ink,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final line in insights)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '• ',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                Expanded(
                  child: Text(
                    line,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AdminColors.ink,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _CohortShiftWatchlistPanel extends StatelessWidget {
  const _CohortShiftWatchlistPanel({required this.signals});

  final List<EmotionalActivityElevationSignal> signals;

  static (Color bg, Color fg, Color border, String label) _badgeStyle(
    String severity,
  ) => switch (severity) {
    'elevated' => (
      AdminColors.redBg,
      AdminColors.redFg,
      AdminColors.redBorder,
      'Elevated',
    ),
    'watch' => (
      AdminColors.amberBg,
      AdminColors.amberFg,
      AdminColors.amberBorder,
      'Watch',
    ),
    'improving' => (
      AdminColors.greenBg,
      AdminColors.greenFg,
      AdminColors.greenBorder,
      'Improving',
    ),
    _ => (
      AdminColors.neutralBg,
      AdminColors.neutralFg,
      AdminColors.neutralBorder,
      'Steady',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final latestWeek = signals.first.currentWeekLabel;
    final baselineLabel = signals.first.baselineLabel;
    return Container(
      key: const Key('emotional_elevation_watchlist'),
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.trending_up_rounded,
                size: 19,
                color: AdminColors.ink,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cohort Week-over-Week Mood Shifts',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: AdminColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Comparing $latestWeek against $baselineLabel (Monday–Saturday school weeks)',
            style: const TextStyle(color: AdminColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < signals.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Builder(
              builder: (context) {
                final signal = signals[i];
                final (bg, fg, border, badgeText) = _badgeStyle(
                  signal.severity,
                );
                final deltaText =
                    '${signal.deltaPoints > 0 ? '+' : ''}${signal.deltaPoints.toStringAsFixed(1)} pts';
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AdminColors.canvas.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AdminColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: border),
                            ),
                            child: Text(
                              badgeText,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: fg,
                              ),
                            ),
                          ),
                          Text(
                            signal.label,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: AdminColors.ink,
                            ),
                          ),
                          Text(
                            '${_formatPercent(signal.currentPercentage)} ($deltaText)',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: fg,
                            ),
                          ),
                          Text(
                            'Prior avg ${_formatPercent(signal.baselinePercentage)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AdminColors.muted,
                            ),
                          ),
                        ],
                      ),
                      if (signal.summary.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          signal.summary,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AdminColors.muted,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

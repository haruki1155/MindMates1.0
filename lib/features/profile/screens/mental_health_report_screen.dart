import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/assessment_explanation_model.dart';
import '../../../models/report_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/insights_provider.dart';
import '../../../providers/report_provider.dart';
import '../../../providers/user_provider.dart';
import '../../student_assessment/widgets/v4_assessment_response_review.dart';
import '../models/mental_health_summary_presentation.dart';
import '../theme/mental_health_summary_theme.dart';
import '../widgets/mental_health_summary_components.dart';

class MentalHealthReportScreen extends StatefulWidget {
  const MentalHealthReportScreen({super.key});

  @override
  State<MentalHealthReportScreen> createState() =>
      _MentalHealthReportScreenState();
}

class _MentalHealthReportScreenState extends State<MentalHealthReportScreen> {
  String? _loadedUserId;
  bool _isRefreshing = false;
  V4AssessmentResponseReviewData? _fullResponseReview;
  V4FullAssessmentResultData? _fullAssessmentResult;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final userId = _currentUserId(hydrate: true);
    if (userId == null || userId.isEmpty || _loadedUserId == userId) return;
    _loadedUserId = userId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadAssessmentSummary(userId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = _watchProviderOrNull<ReportProvider>();
    final userId = _currentUserId();
    final theme = MentalHealthSummaryTheme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackground,
      appBar: AppBar(
        title: const Text('Mental Health Summary'),
        backgroundColor: theme.appBarBackground,
        foregroundColor: theme.appBarForeground,
        elevation: 0,
      ),
      body: userId == null || userId.isEmpty
          ? const _StatusMessage(
              message: 'Please sign in to view your assessment summary.',
            )
          : RefreshIndicator(
              onRefresh: () => _loadAssessmentSummary(userId),
              child: _AssessmentSummaryBody(
                report: provider?.latestReport,
                isLoading: provider?.isLoading ?? false,
                errorMessage: provider?.errorMessage,
                fullResponseReview: _fullResponseReview,
                fullAssessmentResult: _fullAssessmentResult,
              ),
            ),
    );
  }

  Future<void> _loadAssessmentSummary(String userId) async {
    if (_isRefreshing) return;
    final provider = _readProviderOrNull<ReportProvider>();
    if (provider == null) return;
    _isRefreshing = true;
    try {
      // Rebuild on every visit/refresh so the latest of the two allowed weekly
      // full assessments is reflected immediately.
      await provider.refreshWeeklyReport(userId);
      if (mounted) {
        await _readProviderOrNull<InsightsProvider>()?.refreshLoadedContext(
          userId,
        );
      }
      V4AssessmentResponseReviewData? review;
      V4FullAssessmentResultData? fullResult;
      try {
        review = await provider.fetchLatestV4ResponseReview(userId);
      } catch (error, stackTrace) {
        debugPrint('Unable to load saved assessment responses: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      try {
        fullResult = await provider.fetchLatestV4FullAssessmentResult(userId);
      } catch (error, stackTrace) {
        debugPrint('Unable to load saved full assessment result: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      if (mounted && _loadedUserId == userId) {
        setState(() {
          _fullResponseReview = review;
          _fullAssessmentResult = fullResult;
        });
      }
    } finally {
      _isRefreshing = false;
    }
  }

  String? _currentUserId({bool hydrate = false}) {
    final auth = _readProviderOrNull<AuthProvider>();
    final authId =
        auth?.userId ?? (hydrate ? auth?.hydrateCurrentUser() : null);
    if (authId != null && authId.isNotEmpty) return authId;
    final profileId = _readProviderOrNull<UserProvider>()?.user?.id;
    return profileId == null || profileId.isEmpty ? null : profileId;
  }

  T? _readProviderOrNull<T>() {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  T? _watchProviderOrNull<T>() {
    try {
      return context.watch<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }
}

class _AssessmentSummaryBody extends StatelessWidget {
  const _AssessmentSummaryBody({
    required this.report,
    required this.isLoading,
    required this.errorMessage,
    required this.fullResponseReview,
    required this.fullAssessmentResult,
  });

  final ReportModel? report;
  final bool isLoading;
  final String? errorMessage;
  final V4AssessmentResponseReviewData? fullResponseReview;
  final V4FullAssessmentResultData? fullAssessmentResult;

  @override
  Widget build(BuildContext context) {
    if (report == null && isLoading) {
      return const _StatusMessage(child: CircularProgressIndicator());
    }
    if (report == null) {
      return _StatusMessage(
        message:
            errorMessage ??
            'Complete a Quick or Full Assessment to create your mental health summary.',
      );
    }

    final value = report!;
    final hasQuick =
        value.quickAssessmentExplanation != null ||
        value.quickAssessmentStatus != null ||
        value.quickAssessmentSummary != null;
    final hasFull =
        fullAssessmentResult != null ||
        value.fullAssessmentExplanation != null ||
        value.fullAssessmentStatus != null ||
        value.fullAssessmentSummary != null;
    if (!hasQuick && !hasFull) {
      return const _StatusMessage(
        message:
            'Complete a Quick or Full Assessment to create your mental health summary.',
      );
    }

    final theme = MentalHealthSummaryTheme.of(context);
    const gap = MentalHealthSummaryTheme.sectionGap;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (hasFull) ...[
          if (fullAssessmentResult != null)
            _V4FullAssessmentSection(result: fullAssessmentResult!)
          else if (value.fullAssessmentExplanation != null)
            _ExplanationSection(
              title: 'Latest Full Well-Being Assessment',
              explanation: value.fullAssessmentExplanation!,
            )
          else
            _LegacyAssessmentSection(
              title: 'Latest Psychological Assessment',
              status: value.fullAssessmentStatus ?? 'Result available',
              summary:
                  value.fullAssessmentSummary ??
                  'Your latest full assessment result is available.',
              sectorStatuses: value.fullAssessmentDomainStatuses,
              responseReview: fullResponseReview,
            ),
        ],
        if (hasQuick) ...[
          if (hasFull) const SizedBox(height: gap),
          SummaryCollapsibleSection(
            title: 'Quick Assessment',
            subtitle: 'Tap to view your latest quick check-in',
            useHeadingStyle: true,
            child: value.quickAssessmentExplanation != null
                ? _ExplanationSection(
                    title: 'Latest Quick Check-In',
                    explanation: value.quickAssessmentExplanation!,
                  )
                : _LegacyAssessmentSection(
                    title: 'Quick Assessment',
                    status: value.quickAssessmentStatus ?? 'Result available',
                    summary:
                        value.quickAssessmentSummary ??
                        'Your quick assessment result is available.',
                    sectorStatuses: value.quickAssessmentAreaStatuses,
                  ),
          ),
        ],
        const SizedBox(height: gap),
        SummaryHistoryNoteCard(assessmentCount: value.assessmentCount),
        const SizedBox(height: gap),
        const SummaryDisclaimerCard(),
        if (errorMessage != null) ...[
          const SizedBox(height: 12),
          Text(
            errorMessage!,
            textAlign: TextAlign.center,
            style: theme.muted,
          ),
        ],
      ],
    );
  }
}

/// Renders the persisted V4 assessment result using modular overview, action
/// hub, and urgency-sorted collapsible domain accordions.
class _V4FullAssessmentSection extends StatelessWidget {
  const _V4FullAssessmentSection({required this.result});

  final V4FullAssessmentResultData result;

  @override
  Widget build(BuildContext context) {
    final vm = SummaryV4ViewModel.fromResult(result);
    final theme = MentalHealthSummaryTheme.of(context);
    const gap = MentalHealthSummaryTheme.sectionGap;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SummaryOverviewCard(
          title: vm.title,
          statusLabel: vm.profileLabel,
          overallUrgency: vm.profileUrgency,
          summaryHeading: 'Assessment Summary',
          summary: vm.userSummary,
          overallPatternHeading: 'What Your Responses Suggest Overall',
          overallPatternSummary: vm.overallSummary,
          breakdown: vm.breakdown,
        ),
        const SizedBox(height: gap),
        SummaryActionHubCard(
          data: vm.actionHub,
          showEmptyPlaceholders: true,
        ),
        const SizedBox(height: gap),
        SummaryDomainAccordionList(
          title: 'Well-Being Areas',
          items: vm.domains,
          breakdown: vm.breakdown,
        ),
        const SizedBox(height: gap),
        SummarySurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Assessment Responses', style: theme.section),
              const SizedBox(height: 8),
              if (vm.responseReviewAvailable)
                Material(
                  color: Colors.transparent,
                  child: V4AssessmentResponseReview(
                    itemSnapshot: vm.itemSnapshot,
                    responses: vm.responses,
                    domainSummaries: vm.rawDomains,
                  ),
                )
              else
                Text(
                  'Saved assessment responses are unavailable for this result.',
                  style: theme.muted,
                ),
            ],
          ),
        ),
        const SizedBox(height: gap),
        SummaryCollapsibleSection(
          title: 'References & Resources',
          child: Text(
            'Hefferon, K., & Boniwell, I. (2011). Positive Psychology: Theory, Research and Applications. Open University Press. This is a conceptual and questionnaire-design reference, not validation of MindMate.',
            style: theme.muted,
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(vm.disclaimer, style: theme.muted),
        ),
      ],
    );
  }
}

class _ExplanationSection extends StatelessWidget {
  const _ExplanationSection({required this.title, required this.explanation});

  final String title;
  final AssessmentExplanationModel explanation;

  @override
  Widget build(BuildContext context) {
    final vm = SummaryExplanationViewModel.fromExplanation(
      title: title,
      explanation: explanation,
    );
    final theme = MentalHealthSummaryTheme.of(context);
    const gap = MentalHealthSummaryTheme.sectionGap;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SummaryOverviewCard(
          title: vm.title,
          metadata: vm.metadata,
          statusLabel: vm.patternLabel,
          overallUrgency: vm.overallUrgency,
          summaryHeading: 'At a glance',
          summary: vm.summary,
          breakdown: vm.breakdown,
        ),
        if (vm.actionHub.hasContent) ...[
          const SizedBox(height: gap),
          SummaryActionHubCard(
            data: vm.actionHub,
            actionsTitle: 'Options you can try',
            strengthsTitle: 'Your strengths',
          ),
        ],
        if (vm.domains.isNotEmpty) ...[
          const SizedBox(height: gap),
          SummaryDomainAccordionList(
            title: vm.isQuick
                ? 'Brief response indicators'
                : 'Well-being areas',
            subtitle: vm.isQuick
                ? 'Each indicator comes from one quick-check question. It is a prompt for reflection, not a complete category assessment.'
                : null,
            items: vm.domains,
            breakdown: vm.breakdown,
            autoExpandFirstUrgent: false,
          ),
        ],
        if (vm.rationale.isNotEmpty) ...[
          const SizedBox(height: gap),
          SummaryCollapsibleSection(
            title: 'How this profile was formed',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < vm.rationale.length; i++)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: i == vm.rationale.length - 1 ? 0 : 6,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('•  ', style: theme.body),
                        Expanded(
                          child: Text(vm.rationale[i], style: theme.body),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _LegacyAssessmentSection extends StatelessWidget {
  const _LegacyAssessmentSection({
    required this.title,
    required this.status,
    required this.summary,
    required this.sectorStatuses,
    this.responseReview,
  });

  final String title;
  final String status;
  final String summary;
  final Map<String, String> sectorStatuses;
  final V4AssessmentResponseReviewData? responseReview;

  @override
  Widget build(BuildContext context) {
    final vm = SummaryLegacyViewModel.fromData(
      title: title,
      status: status,
      summary: summary,
      sectorStatuses: sectorStatuses,
    );
    final theme = MentalHealthSummaryTheme.of(context);
    const gap = MentalHealthSummaryTheme.sectionGap;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SummaryOverviewCard(
          title: vm.title,
          statusLabel: vm.statusLabel,
          overallUrgency: vm.overallUrgency,
          summary: vm.summary,
          breakdown: vm.breakdown,
        ),
        if (vm.domains.isNotEmpty) ...[
          const SizedBox(height: gap),
          SummaryDomainAccordionList(
            title: 'Well-being status by sector',
            items: vm.domains,
            breakdown: vm.breakdown,
            autoExpandFirstUrgent: false,
          ),
        ],
        if (responseReview != null) ...[
          const SizedBox(height: gap),
          SummarySurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Assessment Responses', style: theme.section),
                const SizedBox(height: 8),
                Material(
                  color: Colors.transparent,
                  child: V4AssessmentResponseReview(
                    itemSnapshot: responseReview!.itemSnapshot,
                    responses: responseReview!.responses,
                    domainSummaries: responseReview!.domainSummaries,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _StatusMessage extends StatelessWidget {
  const _StatusMessage({this.message, this.child});

  final String? message;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = MentalHealthSummaryTheme.of(context);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        SizedBox(
          height: MediaQuery.sizeOf(context).height * .58,
          child: Center(
            child:
                child ??
                Text(
                  message ?? '',
                  textAlign: TextAlign.center,
                  style: theme.body,
                ),
          ),
        ),
      ],
    );
  }
}

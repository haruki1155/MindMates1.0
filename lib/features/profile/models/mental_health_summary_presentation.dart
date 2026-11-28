import '../../../models/assessment_explanation_model.dart';
import '../../student_assessment/services/assessment_summary_text.dart';

/// Semantic urgency tiers for Mental Health Summary cards and domain items.
/// Lower [priorityRank] values represent higher urgency and appear first.
enum SummaryUrgencyLevel {
  urgent(0),
  attention(1),
  steady(2),
  supported(3),
  neutral(4);

  const SummaryUrgencyLevel(this.priorityRank);

  final int priorityRank;

  bool get needsAttention =>
      this == SummaryUrgencyLevel.urgent ||
      this == SummaryUrgencyLevel.attention;
}

/// Maps persisted V4 status codes, explanation pattern codes, and legacy labels
/// into a canonical [SummaryUrgencyLevel] for consistent sorting and styling.
SummaryUrgencyLevel resolveSummaryUrgency(String? rawStatusOrLabel) {
  final raw = rawStatusOrLabel?.trim() ?? '';
  if (raw.isEmpty) return SummaryUrgencyLevel.neutral;

  final compactKey = raw
      .toLowerCase()
      .replaceAll(RegExp(r'[\s_-]+'), '');

  switch (compactKey) {
    case 'supportmayhelp':
    case 'promptfollowup':
      return SummaryUrgencyLevel.urgent;
    case 'somestrain':
    case 'someareasneedattention':
    case 'followupsuggested':
      return SummaryUrgencyLevel.attention;
    case 'mostlysupported':
    case 'generallysteady':
    case 'monitor':
      return SummaryUrgencyLevel.steady;
    case 'supported':
    case 'generallysupported':
    case 'wellbeingsupported':
    case 'routine':
      return SummaryUrgencyLevel.supported;
    case 'moreresponsesneeded':
    case 'insufficientdata':
    case 'incomplete':
      return SummaryUrgencyLevel.neutral;
  }

  final normalized = raw.toLowerCase();
  if (_containsAny(normalized, const [
    'high',
    'prompt',
    'at risk',
    'stronger support',
    'support may be useful',
    'support may be helpful',
    'timely support',
    'needs support',
    'critical',
    'severe',
  ])) {
    return SummaryUrgencyLevel.urgent;
  }

  if (_containsAny(normalized, const [
    'elevated',
    'moderate',
    'watch',
    'follow',
    'some strain',
    'areas to strengthen',
    'additional support',
    'needs improvement',
    'attention',
    'concern',
  ])) {
    return SummaryUrgencyLevel.attention;
  }

  if (_containsAny(normalized, const [
    'mostly supported',
    'generally steady',
    'mild',
  ])) {
    return SummaryUrgencyLevel.steady;
  }

  if (_containsAny(normalized, const [
    'supported',
    'stable',
    'normal',
    'low',
    'minimal',
    'balanced',
    'positive',
    'thriving',
  ])) {
    return SummaryUrgencyLevel.supported;
  }

  return SummaryUrgencyLevel.neutral;
}

bool _containsAny(String value, List<String> needles) {
  for (final needle in needles) {
    if (value.contains(needle)) return true;
  }
  return false;
}

/// Immutable view-model for a single well-being area or sector row.
class SummaryDomainItem {
  const SummaryDomainItem({
    required this.id,
    required this.label,
    required this.statusLabel,
    required this.urgency,
    this.domainId,
    this.summary,
    this.focusInsight,
    this.strengthInsight,
    this.suggestedAction,
    this.reflectionPrompt,
  });

  final String id;
  final String? domainId;
  final String label;
  final String statusLabel;
  final SummaryUrgencyLevel urgency;
  final String? summary;
  final String? focusInsight;
  final String? strengthInsight;
  final String? suggestedAction;
  final String? reflectionPrompt;

  bool get hasDetails =>
      focusInsight != null ||
      strengthInsight != null ||
      suggestedAction != null ||
      reflectionPrompt != null;

  bool get isExpandable => hasDetails || (summary != null && summary!.isNotEmpty);
}

/// Counts domains per urgency tier to drive the overview breakdown strip.
class SummaryUrgencyBreakdown {
  const SummaryUrgencyBreakdown({
    required this.urgentCount,
    required this.attentionCount,
    required this.steadyCount,
    required this.supportedCount,
    required this.neutralCount,
  });

  factory SummaryUrgencyBreakdown.fromItems(List<SummaryDomainItem> items) {
    var urgent = 0;
    var attention = 0;
    var steady = 0;
    var supported = 0;
    var neutral = 0;
    for (final item in items) {
      switch (item.urgency) {
        case SummaryUrgencyLevel.urgent:
          urgent += 1;
        case SummaryUrgencyLevel.attention:
          attention += 1;
        case SummaryUrgencyLevel.steady:
          steady += 1;
        case SummaryUrgencyLevel.supported:
          supported += 1;
        case SummaryUrgencyLevel.neutral:
          neutral += 1;
      }
    }
    return SummaryUrgencyBreakdown(
      urgentCount: urgent,
      attentionCount: attention,
      steadyCount: steady,
      supportedCount: supported,
      neutralCount: neutral,
    );
  }

  final int urgentCount;
  final int attentionCount;
  final int steadyCount;
  final int supportedCount;
  final int neutralCount;

  int get totalCount =>
      urgentCount + attentionCount + steadyCount + supportedCount + neutralCount;

  int get priorityCount => urgentCount + attentionCount;

  bool get hasMixedUrgency {
    var activeBuckets = 0;
    if (urgentCount > 0) activeBuckets += 1;
    if (attentionCount > 0) activeBuckets += 1;
    if (steadyCount > 0) activeBuckets += 1;
    if (supportedCount > 0) activeBuckets += 1;
    if (neutralCount > 0) activeBuckets += 1;
    return activeBuckets > 1;
  }
}

/// Consolidated guidance data rendered in the Prioritized Action Hub card.
class SummaryActionHubData {
  const SummaryActionHubData({
    this.suggestedActions = const [],
    this.focusInsights = const [],
    this.strengthInsights = const [],
    this.followUpGuidance,
  });

  final List<String> suggestedActions;
  final List<String> focusInsights;
  final List<String> strengthInsights;
  final String? followUpGuidance;

  bool get hasContent =>
      suggestedActions.isNotEmpty ||
      focusInsights.isNotEmpty ||
      strengthInsights.isNotEmpty ||
      (followUpGuidance != null && followUpGuidance!.isNotEmpty);
}

/// Returns a new list sorted stably from highest urgency to lowest.
List<SummaryDomainItem> sortDomainsByUrgency(List<SummaryDomainItem> items) {
  if (items.length <= 1) return List<SummaryDomainItem>.of(items);
  final indexed = [
    for (var i = 0; i < items.length; i++) (index: i, item: items[i]),
  ];
  indexed.sort((a, b) {
    final rankDiff =
        a.item.urgency.priorityRank.compareTo(b.item.urgency.priorityRank);
    if (rankDiff != 0) return rankDiff;
    return a.index.compareTo(b.index);
  });
  return [for (final entry in indexed) entry.item];
}

/// UI presentation adapter for a persisted V4 full well-being assessment.
class SummaryV4ViewModel {
  const SummaryV4ViewModel({
    required this.title,
    required this.profileLabel,
    required this.profileUrgency,
    required this.userSummary,
    required this.overallSummary,
    required this.domains,
    required this.breakdown,
    required this.actionHub,
    required this.rawDomains,
    required this.itemSnapshot,
    required this.responses,
    required this.responseReviewAvailable,
    required this.disclaimer,
  });

  factory SummaryV4ViewModel.fromResult(V4FullAssessmentResultData result) {
    final payload = result.payload;
    final calculation = _v4Map(payload['result']);
    final interpretation = _v4Map(payload['interpretation']);
    final rawDomains = _v4Maps(interpretation['domainSummaries']);
    final strengths = _v4Strings(interpretation['strengthInsights']);
    final focus = _v4Strings(interpretation['focusInsights']);
    final actions = _v4Strings(interpretation['suggestedActions']);
    final role = payload['populationRole']?.toString();
    final isEmployee = role == 'teaching' || role == 'nonTeaching';

    final profileStatus = calculation['profileStatus']?.toString();
    final profileLabel = _v4ProfileLabel(profileStatus);
    final profileUrgency = resolveSummaryUrgency(profileStatus ?? profileLabel);

    final userSummary =
        _v4Text(interpretation['userSummary']) ??
        _v4Text(interpretation['studentSummary']) ??
        'Your saved full assessment result is available.';
    final overallSummary = withoutResponseCompleteness(
      _v4Text(interpretation['overallResponseSummary']) ??
          'Your responses are considered across five well-being areas.',
    );

    final mappedDomains = <SummaryDomainItem>[];
    for (var i = 0; i < rawDomains.length; i++) {
      final domain = rawDomains[i];
      final rawDomainId = _v4Text(domain['domainId']);
      final rawStatus = domain['status']?.toString();
      final statusLabel = _v4DomainLabel(rawStatus);
      mappedDomains.add(
        SummaryDomainItem(
          id: rawDomainId ?? 'domain_$i',
          domainId: rawDomainId,
          label: _v4Text(domain['domainLabel']) ?? 'Well-being area',
          statusLabel: statusLabel,
          urgency: resolveSummaryUrgency(rawStatus ?? statusLabel),
          summary:
              _v4Text(domain['summary']) ??
              'This area is available for reflection based on your saved responses.',
          focusInsight: _v4Text(domain['focusInsight']),
          strengthInsight: _v4Text(domain['strengthInsight']),
          suggestedAction: _v4Text(domain['suggestedAction']),
          reflectionPrompt: _v4Text(domain['reflectionPrompt']),
        ),
      );
    }

    final sortedDomains = sortDomainsByUrgency(mappedDomains);
    final itemSnapshot = _v4Maps(payload['itemSnapshot']);
    final responses = _v4Maps(payload['responses']);
    final baseDisclaimer =
        _v4Text(interpretation['disclaimer']) ??
        'This is a non-clinical well-being reflection, not a diagnosis.';

    return SummaryV4ViewModel(
      title: 'Latest Full Well-Being Assessment',
      profileLabel: profileLabel,
      profileUrgency: profileUrgency,
      userSummary: userSummary,
      overallSummary: overallSummary,
      domains: sortedDomains,
      breakdown: SummaryUrgencyBreakdown.fromItems(sortedDomains),
      actionHub: SummaryActionHubData(
        suggestedActions: actions,
        focusInsights: focus,
        strengthInsights: strengths,
      ),
      rawDomains: rawDomains,
      itemSnapshot: itemSnapshot,
      responses: responses,
      responseReviewAvailable:
          itemSnapshot.isNotEmpty &&
          responses.isNotEmpty &&
          rawDomains.isNotEmpty,
      disclaimer: isEmployee
          ? '$baseDisclaimer This result is not a measure of job performance or fitness for work.'
          : baseDisclaimer,
    );
  }

  final String title;
  final String profileLabel;
  final SummaryUrgencyLevel profileUrgency;
  final String userSummary;
  final String overallSummary;
  final List<SummaryDomainItem> domains;
  final SummaryUrgencyBreakdown breakdown;
  final SummaryActionHubData actionHub;
  final List<Map<String, dynamic>> rawDomains;
  final List<Map<String, dynamic>> itemSnapshot;
  final List<Map<String, dynamic>> responses;
  final bool responseReviewAvailable;
  final String disclaimer;
}

/// UI presentation adapter for [AssessmentExplanationModel] (full or quick).
class SummaryExplanationViewModel {
  const SummaryExplanationViewModel({
    required this.title,
    required this.metadata,
    required this.patternLabel,
    required this.overallUrgency,
    required this.summary,
    required this.isQuick,
    required this.domains,
    required this.breakdown,
    required this.actionHub,
    required this.rationale,
  });

  factory SummaryExplanationViewModel.fromExplanation({
    required String title,
    required AssessmentExplanationModel explanation,
  }) {
    final mappedAreas = <SummaryDomainItem>[
      for (var i = 0; i < explanation.areas.length; i++)
        SummaryDomainItem(
          id: 'area_${i}_${explanation.areas[i].name}',
          label: explanation.areas[i].name,
          statusLabel: explanation.areas[i].patternLabel,
          urgency: resolveSummaryUrgency(
            explanation.areas[i].patternCode.isNotEmpty
                ? explanation.areas[i].patternCode
                : explanation.areas[i].patternLabel,
          ),
          summary: explanation.areas[i].explanation.isNotEmpty
              ? explanation.areas[i].explanation
              : null,
          suggestedAction: explanation.areas[i].suggestedAction.isNotEmpty
              ? explanation.areas[i].suggestedAction
              : null,
        ),
    ];

    final sortedAreas = sortDomainsByUrgency(mappedAreas);
    final overallUrgency = resolveSummaryUrgency(
      explanation.patternCode.isNotEmpty
          ? explanation.patternCode
          : explanation.patternLabel,
    );

    return SummaryExplanationViewModel(
      title: title,
      metadata: _formatMetadata(explanation),
      patternLabel: explanation.patternLabel,
      overallUrgency: overallUrgency,
      summary: explanation.summary,
      isQuick: explanation.isQuick,
      domains: sortedAreas,
      breakdown: SummaryUrgencyBreakdown.fromItems(sortedAreas),
      actionHub: SummaryActionHubData(
        suggestedActions: explanation.suggestedActions,
        focusInsights: explanation.focusInsights,
        strengthInsights: explanation.strengthInsights,
        followUpGuidance: explanation.followUpGuidance.isNotEmpty
            ? explanation.followUpGuidance
            : null,
      ),
      rationale: explanation.rationale,
    );
  }

  final String title;
  final String metadata;
  final String patternLabel;
  final SummaryUrgencyLevel overallUrgency;
  final String summary;
  final bool isQuick;
  final List<SummaryDomainItem> domains;
  final SummaryUrgencyBreakdown breakdown;
  final SummaryActionHubData actionHub;
  final List<String> rationale;

  static String _formatMetadata(AssessmentExplanationModel value) {
    final parts = <String>[];
    final date = value.completedAt;
    if (date != null) {
      parts.add('${_month(date.month)} ${date.day}, ${date.year}');
    }
    parts.add('Past ${value.recallPeriodDays} days');
    if (value.presentedCount > 0) {
      parts.add('${value.answeredCount}/${value.presentedCount} answered');
    }
    return parts.join('  •  ');
  }
}

/// UI presentation adapter for legacy/compact report summary payloads.
class SummaryLegacyViewModel {
  const SummaryLegacyViewModel({
    required this.title,
    required this.statusLabel,
    required this.overallUrgency,
    required this.summary,
    required this.domains,
    required this.breakdown,
  });

  factory SummaryLegacyViewModel.fromData({
    required String title,
    required String status,
    required String summary,
    required Map<String, String> sectorStatuses,
  }) {
    final statusLabel = readableSummaryStatus(status);
    final mappedSectors = <SummaryDomainItem>[
      for (final entry in sectorStatuses.entries)
        SummaryDomainItem(
          id: 'sector_${entry.key}',
          label: entry.key,
          statusLabel: readableSummaryStatus(entry.value),
          urgency: resolveSummaryUrgency(entry.value),
        ),
    ];
    final sortedSectors = sortDomainsByUrgency(mappedSectors);

    return SummaryLegacyViewModel(
      title: title,
      statusLabel: statusLabel,
      overallUrgency: resolveSummaryUrgency(status),
      summary: summary,
      domains: sortedSectors,
      breakdown: SummaryUrgencyBreakdown.fromItems(sortedSectors),
    );
  }

  final String title;
  final String statusLabel;
  final SummaryUrgencyLevel overallUrgency;
  final String summary;
  final List<SummaryDomainItem> domains;
  final SummaryUrgencyBreakdown breakdown;
}

String readableSummaryStatus(String value) {
  final spaced = value
      .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
      .replaceAll('_', ' ')
      .trim();
  if (spaced.isEmpty) return 'Result available';
  return '${spaced[0].toUpperCase()}${spaced.substring(1)}';
}

Map<String, dynamic> _v4Map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};

List<Map<String, dynamic>> _v4Maps(Object? value) => value is List
    ? value
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false)
    : const [];

List<String> _v4Strings(Object? value) => value is List
    ? value
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .toList(growable: false)
    : const [];

String? _v4Text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

String _v4ProfileLabel(String? value) => switch (value) {
  'generallySupported' => 'Well-being appears generally supported.',
  'mostlySupported' => 'Mostly supported, with an area to explore.',
  'someAreasNeedAttention' => 'Some areas may benefit from attention.',
  'supportMayHelp' => 'Support may be helpful right now.',
  _ => 'More responses are needed for a complete profile.',
};

String _v4DomainLabel(String? value) => switch (value) {
  'supported' => 'Supported at present',
  'mostlySupported' => 'Mostly supported',
  'someStrain' => 'Some strain indicated',
  'supportMayHelp' => 'Support may be helpful',
  _ => 'More responses needed',
};

String _month(int month) => const [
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
][month - 1];

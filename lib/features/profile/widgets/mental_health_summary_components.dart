import 'package:flutter/material.dart';

import '../../student_assessment/widgets/assessment_domain_illustration.dart';
import '../models/mental_health_summary_presentation.dart';
import '../theme/mental_health_summary_theme.dart';

/// Base surface container for all Mental Health Summary cards.
class SummarySurfaceCard extends StatelessWidget {
  const SummarySurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.backgroundColor,
    this.topAccentColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final Color? topAccentColor;

  @override
  Widget build(BuildContext context) {
    final theme = MentalHealthSummaryTheme.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: backgroundColor ?? theme.surface,
        borderRadius: BorderRadius.circular(MentalHealthSummaryTheme.cardRadius),
        border: Border.all(color: theme.border),
        boxShadow: [
          BoxShadow(
            color: theme.shadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (topAccentColor != null)
            Container(height: 4, color: topAccentColor),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// Semantic status pill styled with [MentalHealthSummaryTheme.statusToken].
class SummaryStatusBadge extends StatelessWidget {
  const SummaryStatusBadge({
    super.key,
    required this.label,
    required this.urgency,
    this.compact = false,
  });

  final String label;
  final SummaryUrgencyLevel urgency;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = MentalHealthSummaryTheme.of(context);
    final token = theme.statusToken(urgency);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 11,
        vertical: compact ? 5 : 7,
      ),
      decoration: BoxDecoration(
        color: token.background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: token.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(token.icon, size: compact ? 13 : 15, color: token.foreground),
          SizedBox(width: compact ? 5 : 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: token.foreground,
                fontSize: compact ? 11.5 : 12.5,
                height: 1.2,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Top Overview Card surfacing overall status, urgency breakdown, and summary.
class SummaryOverviewCard extends StatelessWidget {
  const SummaryOverviewCard({
    super.key,
    required this.title,
    required this.statusLabel,
    required this.overallUrgency,
    required this.summary,
    this.metadata,
    this.summaryHeading,
    this.overallPatternHeading,
    this.overallPatternSummary,
    this.breakdown,
  });

  final String title;
  final String statusLabel;
  final SummaryUrgencyLevel overallUrgency;
  final String summary;
  final String? metadata;
  final String? summaryHeading;
  final String? overallPatternHeading;
  final String? overallPatternSummary;
  final SummaryUrgencyBreakdown? breakdown;

  @override
  Widget build(BuildContext context) {
    final theme = MentalHealthSummaryTheme.of(context);
    final statusToken = theme.statusToken(overallUrgency);
    final showBreakdown = breakdown != null && breakdown!.totalCount > 1;

    return SummarySurfaceCard(
      key: const ValueKey('summary-overview-card'),
      topAccentColor: statusToken.foreground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.heading),
          if (metadata != null && metadata!.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(metadata!, style: theme.muted),
          ],
          const SizedBox(height: 10),
          SummaryStatusBadge(label: statusLabel, urgency: overallUrgency),
          if (showBreakdown) ...[
            const SizedBox(height: 12),
            _UrgencyBreakdownStrip(breakdown: breakdown!),
          ],
          const SizedBox(height: 14),
          if (summaryHeading != null) ...[
            Text(summaryHeading!, style: theme.section),
            const SizedBox(height: 6),
          ],
          Text(summary, style: theme.body),
          if (overallPatternSummary != null &&
              overallPatternSummary!.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.surfaceElevated,
                borderRadius: BorderRadius.circular(
                  MentalHealthSummaryTheme.innerRadius,
                ),
                border: Border.all(color: theme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (overallPatternHeading != null) ...[
                    Text(overallPatternHeading!, style: theme.section),
                    const SizedBox(height: 5),
                  ],
                  Text(overallPatternSummary!, style: theme.body),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _UrgencyBreakdownStrip extends StatelessWidget {
  const _UrgencyBreakdownStrip({required this.breakdown});

  final SummaryUrgencyBreakdown breakdown;

  @override
  Widget build(BuildContext context) {
    final theme = MentalHealthSummaryTheme.of(context);
    final pills = <({String label, SummaryUrgencyLevel level})>[
      if (breakdown.urgentCount > 0)
        (
          label:
              '${breakdown.urgentCount} ${breakdown.urgentCount == 1 ? 'priority area' : 'priority areas'}',
          level: SummaryUrgencyLevel.urgent,
        ),
      if (breakdown.attentionCount > 0)
        (
          label:
              '${breakdown.attentionCount} ${breakdown.attentionCount == 1 ? 'area to watch' : 'areas to watch'}',
          level: SummaryUrgencyLevel.attention,
        ),
      if (breakdown.steadyCount > 0)
        (
          label: '${breakdown.steadyCount} steady',
          level: SummaryUrgencyLevel.steady,
        ),
      if (breakdown.supportedCount > 0)
        (
          label: '${breakdown.supportedCount} supportive',
          level: SummaryUrgencyLevel.supported,
        ),
      if (breakdown.neutralCount > 0)
        (
          label: '${breakdown.neutralCount} pending',
          level: SummaryUrgencyLevel.neutral,
        ),
    ];

    if (pills.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final pill in pills)
          Builder(
            builder: (context) {
              final token = theme.statusToken(pill.level);
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: token.background,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: token.foreground,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        pill.label,
                        style: TextStyle(
                          color: token.foreground,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Prioritized Action Hub surfacing next steps, focus areas, and strengths.
class SummaryActionHubCard extends StatelessWidget {
  const SummaryActionHubCard({
    super.key,
    required this.data,
    this.actionsTitle = 'Suggested Next Steps',
    this.focusTitle = 'Areas to Explore',
    this.strengthsTitle = 'Strengths',
    this.showEmptyPlaceholders = false,
  });

  final SummaryActionHubData data;
  final String actionsTitle;
  final String focusTitle;
  final String strengthsTitle;
  final bool showEmptyPlaceholders;

  @override
  Widget build(BuildContext context) {
    if (!showEmptyPlaceholders && !data.hasContent) {
      return const SizedBox.shrink();
    }
    final theme = MentalHealthSummaryTheme.of(context);
    final attentionToken = theme.statusToken(SummaryUrgencyLevel.attention);
    final supportedToken = theme.statusToken(SummaryUrgencyLevel.supported);

    return SummarySurfaceCard(
      key: const ValueKey('summary-action-hub-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (data.suggestedActions.isNotEmpty || showEmptyPlaceholders) ...[
            _ActionStepsBox(
              title: actionsTitle,
              steps: data.suggestedActions,
              emptyText:
                  'Choose one small, supportive step that feels practical this week.',
            ),
          ],
          if (data.focusInsights.isNotEmpty || showEmptyPlaceholders) ...[
            const SizedBox(height: 14),
            _InsightGroup(
              title: focusTitle,
              icon: attentionToken.icon,
              iconColor: attentionToken.foreground,
              items: data.focusInsights,
              emptyText:
                  'No specific areas to explore were included with this saved result.',
            ),
          ],
          if (data.strengthInsights.isNotEmpty || showEmptyPlaceholders) ...[
            const SizedBox(height: 14),
            _InsightGroup(
              title: strengthsTitle,
              icon: supportedToken.icon,
              iconColor: supportedToken.foreground,
              items: data.strengthInsights,
              emptyText:
                  'No specific strengths were included with this saved result.',
            ),
          ],
          if (data.followUpGuidance != null &&
              data.followUpGuidance!.isNotEmpty) ...[
            const SizedBox(height: 14),
            Divider(height: 1, color: theme.divider),
            const SizedBox(height: 14),
            Text('Support options', style: theme.section),
            const SizedBox(height: 8),
            SummaryStatusBadge(
              label: data.followUpGuidance!,
              urgency: resolveSummaryUrgency(data.followUpGuidance),
            ),
            const SizedBox(height: 6),
            Text(
              'This guidance considers response coverage and possible day-to-day effects. Counseling is an optional, confidential source of support and this profile is not a diagnosis.',
              style: theme.muted,
            ),
          ],
        ],
      ),
    );
  }
}

class _ActionStepsBox extends StatelessWidget {
  const _ActionStepsBox({
    required this.title,
    required this.steps,
    required this.emptyText,
  });

  final String title;
  final List<String> steps;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final theme = MentalHealthSummaryTheme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.surfaceElevated,
        borderRadius: BorderRadius.circular(
          MentalHealthSummaryTheme.innerRadius,
        ),
        border: Border.all(color: theme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.explore_outlined,
                size: 17,
                color: theme.accent,
              ),
              const SizedBox(width: 7),
              Expanded(child: Text(title, style: theme.section)),
            ],
          ),
          const SizedBox(height: 8),
          if (steps.isEmpty)
            Text(emptyText, style: theme.muted)
          else
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding: EdgeInsets.only(bottom: i == steps.length - 1 ? 0 : 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: theme.accentSoft,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          color: theme.accent,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(child: Text(steps[i], style: theme.body)),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _InsightGroup extends StatelessWidget {
  const _InsightGroup({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.items,
    required this.emptyText,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final List<String> items;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final theme = MentalHealthSummaryTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 17, color: iconColor),
            const SizedBox(width: 7),
            Expanded(child: Text(title, style: theme.section)),
          ],
        ),
        const SizedBox(height: 7),
        if (items.isEmpty)
          Text(emptyText, style: theme.muted)
        else
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i == items.length - 1 ? 0 : 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•  ', style: theme.body),
                  Expanded(child: Text(items[i], style: theme.body)),
                ],
              ),
            ),
      ],
    );
  }
}

/// Renders urgency-sorted domain items as collapsible accordions or compact rows.
class SummaryDomainAccordionList extends StatelessWidget {
  const SummaryDomainAccordionList({
    super.key,
    required this.title,
    required this.items,
    required this.breakdown,
    this.subtitle,
    this.emptyText,
    this.autoExpandFirstUrgent = true,
  });

  final String title;
  final List<SummaryDomainItem> items;
  final SummaryUrgencyBreakdown breakdown;
  final String? subtitle;
  final String? emptyText;
  final bool autoExpandFirstUrgent;

  @override
  Widget build(BuildContext context) {
    final theme = MentalHealthSummaryTheme.of(context);
    final showPriorityPill = items.length > 1 && breakdown.hasMixedUrgency;

    return Column(
      key: const ValueKey('summary-domain-list'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(title, style: theme.section),
              if (showPriorityPill)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: theme.surfaceElevated,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: theme.border),
                  ),
                  child: Text('Sorted by priority', style: theme.caption),
                ),
            ],
          ),
        ),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(subtitle!, style: theme.muted),
        ],
        const SizedBox(height: 10),
        if (items.isEmpty)
          SummarySurfaceCard(
            child: Text(
              emptyText ??
                  'Detailed area-by-area reflections were not included with this saved result.',
              style: theme.muted,
            ),
          )
        else
          for (var i = 0; i < items.length; i++) ...[
            if (items[i].isExpandable)
              SummaryDomainAccordionTile(
                item: items[i],
                initiallyExpanded:
                    autoExpandFirstUrgent &&
                    i == 0 &&
                    items[i].urgency.needsAttention &&
                    items[i].hasDetails,
              )
            else
              _SummaryCompactSectorCard(item: items[i]),
            if (i < items.length - 1) const SizedBox(height: 10),
          ],
      ],
    );
  }
}

/// Collapsible accordion card for a single domain's status, reflection, and prompts.
class SummaryDomainAccordionTile extends StatelessWidget {
  const SummaryDomainAccordionTile({
    super.key,
    required this.item,
    this.initiallyExpanded = false,
  });

  final SummaryDomainItem item;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final theme = MentalHealthSummaryTheme.of(context);
    final token = theme.statusToken(item.urgency);
    final details = <(String, String)>[
      if (item.focusInsight != null) ('What to notice', item.focusInsight!),
      if (item.strengthInsight != null)
        ('Supportive pattern', item.strengthInsight!),
      if (item.suggestedAction != null)
        ('A practical next step', item.suggestedAction!),
      if (item.reflectionPrompt != null)
        ('Reflection prompt', item.reflectionPrompt!),
    ];

    return SummarySurfaceCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: Material(
          color: Colors.transparent,
          child: ExpansionTile(
            key: ValueKey('summary-domain-accordion-${item.id}'),
            initiallyExpanded: initiallyExpanded,
            shape: const Border(),
            collapsedShape: const Border(),
            iconColor: theme.textPrimary,
            collapsedIconColor: theme.textMuted,
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 6,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            leading: ExcludeSemantics(
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: token.background,
                  shape: BoxShape.circle,
                  border: Border.all(color: token.border),
                ),
                child: Icon(
                  assessmentDomainIcon(item.domainId),
                  size: 20,
                  color: token.foreground,
                ),
              ),
            ),
            title: Text(item.label, style: theme.bodyStrong),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SummaryStatusBadge(
                    label: item.statusLabel,
                    urgency: item.urgency,
                    compact: true,
                  ),
                  if (item.summary != null && item.summary!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(item.summary!, style: theme.muted),
                  ],
                ],
              ),
            ),
            children: [
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: token.foreground, width: 3),
                  ),
                ),
                padding: const EdgeInsets.only(left: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (details.isNotEmpty)
                      for (var i = 0; i < details.length; i++)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: i == details.length - 1 ? 0 : 10,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(details[i].$1, style: theme.bodyStrong),
                              const SizedBox(height: 2),
                              Text(details[i].$2, style: theme.muted),
                            ],
                          ),
                        )
                    else
                      Text(
                        'No extra reflection prompts were included for this area.',
                        style: theme.muted,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryCompactSectorCard extends StatelessWidget {
  const _SummaryCompactSectorCard({required this.item});

  final SummaryDomainItem item;

  @override
  Widget build(BuildContext context) {
    final theme = MentalHealthSummaryTheme.of(context);
    final token = theme.statusToken(item.urgency);

    return SummarySurfaceCard(
      key: ValueKey('summary-domain-row-${item.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: token.background,
                shape: BoxShape.circle,
                border: Border.all(color: token.border),
              ),
              child: Icon(
                assessmentDomainIcon(item.domainId),
                size: 18,
                color: token.foreground,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.label, style: theme.bodyStrong),
                const SizedBox(height: 6),
                SummaryStatusBadge(
                  label: item.statusLabel,
                  urgency: item.urgency,
                  compact: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Reusable themed collapsible section card (Quick Assessment, Rationale, References).
class SummaryCollapsibleSection extends StatelessWidget {
  const SummaryCollapsibleSection({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.initiallyExpanded = false,
    this.useHeadingStyle = false,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final bool initiallyExpanded;
  final bool useHeadingStyle;

  @override
  Widget build(BuildContext context) {
    final theme = MentalHealthSummaryTheme.of(context);
    return SummarySurfaceCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: Material(
          color: Colors.transparent,
          child: ExpansionTile(
            initiallyExpanded: initiallyExpanded,
            shape: const Border(),
            collapsedShape: const Border(),
            iconColor: theme.textPrimary,
            collapsedIconColor: theme.textMuted,
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 4,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            title: Text(
              title,
              style: useHeadingStyle ? theme.heading : theme.section,
            ),
            subtitle: subtitle == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle!, style: theme.muted),
                  ),
            children: [
              Align(alignment: Alignment.centerLeft, child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// Weekly assessment history note footer card.
class SummaryHistoryNoteCard extends StatelessWidget {
  const SummaryHistoryNoteCard({super.key, required this.assessmentCount});

  final int assessmentCount;

  @override
  Widget build(BuildContext context) {
    final theme = MentalHealthSummaryTheme.of(context);
    return SummarySurfaceCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.history_rounded, color: theme.accent, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$assessmentCount assessment${assessmentCount == 1 ? '' : 's'} completed this week. Each card shows the latest available result for that assessment type, which may be from a different date. Authorized staff can review the complete history.',
              style: theme.body,
            ),
          ),
        ],
      ),
    );
  }
}

/// Non-diagnostic disclaimer footer card.
class SummaryDisclaimerCard extends StatelessWidget {
  const SummaryDisclaimerCard({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = MentalHealthSummaryTheme.of(context);
    return SummarySurfaceCard(
      backgroundColor: theme.surfaceElevated,
      child: Text(
        'These response patterns support self-reflection. They do not label you, provide a diagnosis, or replace evaluation by a qualified professional. Seek urgent local help if you may be in immediate danger.',
        style: theme.body,
      ),
    );
  }
}

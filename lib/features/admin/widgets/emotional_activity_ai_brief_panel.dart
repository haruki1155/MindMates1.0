import 'package:flutter/material.dart';

import '../../../repositories/admin_portal_repository.dart';
import '../../../services/firebase/firebase_error_message.dart';
import '../domain/report_generation_models.dart';
import '../theme/admin_theme.dart';

/// On-demand Gemini AI Analytics Brief + Campus Snapshot Memory panel.
///
/// Sends ONLY anonymized aggregate metrics to the server-side Gemini callable
/// (zero student names, numbers, or journal notes leave Firebase). Counselors
/// and Super-Admins can also attach institutional campus context tags (e.g.
/// Midterm Exams, Clinical Duty) to remembered Mon–Sat weekly snapshots so
/// future AI briefs learn recurring campus patterns.
class EmotionalActivityAiBriefPanel extends StatefulWidget {
  const EmotionalActivityAiBriefPanel({
    super.key,
    required this.repository,
    required this.report,
    required this.userCategory,
    required this.department,
    required this.program,
    required this.emotionalSource,
    this.periodLabel,
    this.dateRange,
  });

  final AdminPortalRepository repository;
  final AdminReportAnalytics report;
  final String userCategory;
  final String department;
  final String program;
  final String emotionalSource;
  final String? periodLabel;
  final DateTimeRange? dateRange;

  @override
  State<EmotionalActivityAiBriefPanel> createState() =>
      _EmotionalActivityAiBriefPanelState();
}

class _EmotionalActivityAiBriefPanelState
    extends State<EmotionalActivityAiBriefPanel> {
  EmotionalActivityAiBrief? _brief;
  bool _loading = false;
  String? _error;
  String _lastScopeSignature = '';

  String get _scopeSignature =>
      '${widget.report.population.schoolYear}|${widget.userCategory}|${widget.department}|${widget.program}|${widget.emotionalSource}|${widget.periodLabel ?? 'whole'}|${widget.report.emotionalActivity.dataSummary.totalRecords}|${widget.report.emotionalActivity.dataSummary.lastRecordAt?.toIso8601String() ?? ''}';

  @override
  void initState() {
    super.initState();
    _lastScopeSignature = _scopeSignature;
  }

  @override
  void didUpdateWidget(covariant EmotionalActivityAiBriefPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextSig = _scopeSignature;
    if (nextSig != _lastScopeSignature) {
      _lastScopeSignature = nextSig;
      // Clear stale brief when filters or underlying fetched live counts change.
      _brief = null;
      _error = null;
    }
  }

  Future<void> _generate({bool forceRefresh = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.repository.generateEmotionalActivityAiBrief(
        userCategory: widget.userCategory,
        appointmentDepartment: widget.department,
        program: widget.program,
        schoolYear: widget.report.population.schoolYear,
        periodLabel: widget.periodLabel,
        startDate: widget.dateRange?.start,
        endDate: widget.dateRange?.end,
        emotionalSource: widget.emotionalSource,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _brief = result;
        _loading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = FirebaseErrorMessage.describe(
          err,
          fallback:
              'Unable to generate the AI analytics brief right now. Make sure the latest Cloud Functions are deployed and try again.',
        );
        _loading = false;
      });
    }
  }

  Future<void> _editCampusContext(CampusEmotionalSnapshot snapshot) async {
    final selectedTags = Set<String>.from(snapshot.contextTags);
    final noteController = TextEditingController(text: snapshot.contextNote);
    final saved = await showDialog<({List<String> tags, String note})>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Tag Campus Context · ${snapshot.weekLabel}'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 460,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tell Campus Memory what happened on campus during this Monday–Saturday week so future Gemini AI briefs recognize recurring stress periods.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AdminColors.muted,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tag in kCampusContextTags)
                        FilterChip(
                          label: Text(tag),
                          selected: selectedTags.contains(tag),
                          onSelected: (checked) => setDialogState(() {
                            if (checked) {
                              if (selectedTags.length < 5) {
                                selectedTags.add(tag);
                              }
                            } else {
                              selectedTags.remove(tag);
                            }
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: noteController,
                    maxLength: 200,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Short institutional note (optional)',
                      hintText:
                          'e.g., Midterm exam week for Nursing & Engineering (no student names)',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop((
                tags: selectedTags.toList(growable: false),
                note: noteController.text.trim(),
              )),
              child: const Text('Save to Campus Memory'),
            ),
          ],
        ),
      ),
    );
    noteController.dispose();
    if (saved == null || !mounted) return;

    try {
      final updated = await widget.repository.saveEmotionalCampusContext(
        schoolYear: snapshot.schoolYear.isNotEmpty
            ? snapshot.schoolYear
            : widget.report.population.schoolYear,
        weekKey: snapshot.weekKey,
        weekLabel: snapshot.weekLabel,
        appointmentDepartment: widget.department,
        collegeLabel: widget.report.filters.collegeLabel,
        contextTags: saved.tags,
        contextNote: saved.note,
      );
      if (!mounted) return;
      final current = _brief;
      if (current != null) {
        final nextSnapshots = current.memorySnapshots
            .map((s) => s.snapshotId == updated.snapshotId ? updated : s)
            .toList(growable: false);
        setState(() {
          _brief = EmotionalActivityAiBrief(
            headline: current.headline,
            executiveSummary: current.executiveSummary,
            keyPatterns: current.keyPatterns,
            memoryComparison: current.memoryComparison,
            recommendedActions: current.recommendedActions,
            confidenceNote: current.confidenceNote,
            disclaimer: current.disclaimer,
            provider: current.provider,
            model: current.model,
            generatedAt: current.generatedAt,
            cached: current.cached,
            scopeKey: current.scopeKey,
            scopeLabel: current.scopeLabel,
            memorySnapshotsUsed: nextSnapshots.length,
            memorySnapshots: nextSnapshots,
          );
        });
      }
      // Refresh AI brief with newly taught campus context.
      await _generate(forceRefresh: true);
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            FirebaseErrorMessage.describe(
              err,
              fallback: 'Could not save campus context to memory.',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final brief = _brief;
    return Container(
      key: const Key('emotional_ai_brief_panel'),
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AdminColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AdminColors.violetBorder.withValues(alpha: 0.75),
        ),
      ),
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
                      color: AdminColors.violetBg,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Icon(
                      Icons.auto_awesome_outlined,
                      size: 19,
                      color: AdminColors.violetFg,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Flexible(
                    child: Text(
                      'Gemini AI Analytics Brief & Campus Memory',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: AdminColors.ink,
                      ),
                    ),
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
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AdminColors.greenBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AdminColors.greenBorder),
                    ),
                    child: const Text(
                      'Zero-PII aggregates · RA 10173',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AdminColors.greenFg,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    key: const Key('emotional_ai_generate_btn'),
                    onPressed: _loading
                        ? null
                        : () => _generate(forceRefresh: brief != null),
                    icon: _loading
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            brief == null
                                ? Icons.auto_awesome_rounded
                                : Icons.refresh_rounded,
                            size: 16,
                          ),
                    label: Text(
                      _loading
                          ? 'Analyzing...'
                          : brief == null
                          ? 'Generate AI Brief'
                          : 'Regenerate',
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_error != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AdminColors.redBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AdminColors.redBorder),
              ),
              child: Text(
                _error!,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AdminColors.redFg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ] else if (brief == null) ...[
            const Text(
              'Click "Generate AI Brief" for a plain-English Gemini interpretation of these live counts, Mon–Sat negative mood trends, and saved Campus Snapshot Memory. You can also tag weekly campus events (Midterms, Finals, Clinical Duty) so future briefs learn recurring stress patterns.',
              style: TextStyle(
                fontSize: 12.5,
                color: AdminColors.muted,
                height: 1.45,
              ),
            ),
          ] else ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _MetaBadge(
                  label: brief.isGemini
                      ? 'Gemini AI (${brief.model})'
                      : 'Structured Analytics Fallback',
                  bg: brief.isGemini
                      ? AdminColors.violetBg
                      : AdminColors.neutralBg,
                  fg: brief.isGemini
                      ? AdminColors.violetFg
                      : AdminColors.neutralFg,
                ),
                _MetaBadge(
                  label: brief.cached ? 'Cached snapshot' : 'Freshly generated',
                  bg: AdminColors.blueBg,
                  fg: AdminColors.blueFg,
                ),
                _MetaBadge(
                  label:
                      '${brief.memorySnapshotsUsed} Mon–Sat ${brief.memorySnapshotsUsed == 1 ? 'week' : 'weeks'} in Campus Memory',
                  bg: AdminColors.amberBg,
                  fg: AdminColors.amberFg,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AdminColors.violetBg.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AdminColors.violetBorder.withValues(alpha: 0.6),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    brief.headline,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: AdminColors.ink,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    brief.executiveSummary,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AdminColors.ink,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 760;
                final patternsCard = _BulletSection(
                  title: 'Key Patterns Found',
                  icon: Icons.insights_outlined,
                  items: brief.keyPatterns,
                );
                final actionsCard = _BulletSection(
                  title: 'Suggested PACC Actions',
                  icon: Icons.task_alt_outlined,
                  items: brief.recommendedActions,
                );
                if (!wide) {
                  return Column(
                    children: [
                      patternsCard,
                      const SizedBox(height: 12),
                      actionsCard,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: patternsCard),
                    const SizedBox(width: 14),
                    Expanded(child: actionsCard),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AdminColors.accentFaint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AdminColors.accent.withValues(alpha: 0.7),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.history_edu_outlined,
                        size: 17,
                        color: AdminColors.accentStrong,
                      ),
                      SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'Campus Snapshot Memory (What the System Learned)',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AdminColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    brief.memoryComparison,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AdminColors.ink,
                      height: 1.4,
                    ),
                  ),
                  if (brief.memorySnapshots.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final snap in brief.memorySnapshots.take(6))
                          _SnapshotMemoryCard(
                            snapshot: snap,
                            onEditTags: () => _editCampusContext(snap),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${brief.confidenceNote} ${brief.disclaimer}',
              style: const TextStyle(
                fontSize: 11.5,
                color: AdminColors.muted,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({required this.label, required this.bg, required this.fg});

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(999),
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

class _BulletSection extends StatelessWidget {
  const _BulletSection({
    required this.title,
    required this.icon,
    required this.items,
  });

  final String title;
  final IconData icon;
  final List<String> items;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AdminColors.canvas.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AdminColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: AdminColors.ink),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AdminColors.ink,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '• ',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                Expanded(
                  child: Text(
                    item,
                    style: const TextStyle(
                      fontSize: 12.5,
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

class _SnapshotMemoryCard extends StatelessWidget {
  const _SnapshotMemoryCard({
    required this.snapshot,
    required this.onEditTags,
  });

  final CampusEmotionalSnapshot snapshot;
  final VoidCallback onEditTags;

  @override
  Widget build(BuildContext context) => Container(
    key: Key('campus_snapshot_${snapshot.weekKey}'),
    constraints: const BoxConstraints(minWidth: 210, maxWidth: 280),
    padding: const EdgeInsets.all(11),
    decoration: BoxDecoration(
      color: AdminColors.surface,
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: AdminColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          snapshot.weekLabel,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: AdminColors.ink,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          '${snapshot.totalRecords} logs · '
          '${snapshot.negativeShare != null ? '${snapshot.negativeShare!.toStringAsFixed(0)}% neg' : '—'} · '
          '${snapshot.elevatedStudentCount} elevated',
          style: const TextStyle(
            fontSize: 11.5,
            color: AdminColors.muted,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (snapshot.contextTags.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final tag in snapshot.contextTags)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AdminColors.violetBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    tag,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AdminColors.violetFg,
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (snapshot.contextNote.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            snapshot.contextNote,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: AdminColors.muted,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
        const SizedBox(height: 6),
        TextButton.icon(
          key: Key('campus_snapshot_tag_btn_${snapshot.weekKey}'),
          onPressed: onEditTags,
          icon: const Icon(Icons.sell_outlined, size: 13),
          label: Text(
            snapshot.contextTags.isEmpty ? 'Tag week context' : 'Edit tags',
            style: const TextStyle(fontSize: 11.5),
          ),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ],
    ),
  );
}

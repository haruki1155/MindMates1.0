import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../core/utils/firestore_mapper.dart';
import '../../../database/firestore_collections.dart';
import '../../../models/secret_chat_model.dart';
import '../theme/admin_theme.dart';

/// One reported Secret Chat post or reply awaiting a staff decision.
class ForumReportItem {
  const ForumReportItem({
    required this.targetType,
    required this.targetId,
    required this.preview,
    required this.reportCount,
    required this.reasons,
    required this.status,
    this.latestDetails = '',
  });

  factory ForumReportItem.fromJson(Map<String, dynamic> json) {
    return ForumReportItem(
      targetType: json['targetType'] == 'comment'
          ? SecretChatReportTarget.comment
          : SecretChatReportTarget.post,
      targetId: (json['targetId'] ?? '').toString(),
      preview: (json['preview'] ?? '').toString(),
      reportCount: intFromFirestore(json['reportCount']),
      reasons: [
        if (json['reasons'] is List)
          for (final reason in json['reasons'] as List) reason.toString(),
      ],
      status: (json['status'] ?? 'open').toString(),
      latestDetails: (json['latestDetails'] ?? '').toString(),
    );
  }

  final SecretChatReportTarget targetType;
  final String targetId;
  final String preview;
  final int reportCount;
  final List<String> reasons;
  final String status;
  final String latestDetails;

  bool get isHidden => status == 'under_review';
}

/// Reads open reports and sends staff decisions to the trusted callable.
class ForumReportsSource {
  ForumReportsSource({this.firestore, this.functions});

  final FirebaseFirestore? firestore;
  final FirebaseFunctions? functions;

  Future<List<ForumReportItem>> fetchOpen() async {
    final snapshot = await (firestore ?? FirebaseFirestore.instance)
        .collection(FirestoreCollections.secretChatReportSummaries)
        .where('resolved', isEqualTo: false)
        .limit(200)
        .get();
    final items = [
      for (final doc in snapshot.docs) ForumReportItem.fromJson(doc.data()),
    ];
    // Hidden items first, then the most reported.
    items.sort((a, b) {
      if (a.isHidden != b.isHidden) return a.isHidden ? -1 : 1;
      return b.reportCount.compareTo(a.reportCount);
    });
    return items;
  }

  Future<void> moderate(ForumReportItem item, {required bool restore}) async {
    await (functions ?? FirebaseFunctions.instance)
        .httpsCallable('moderateSecretChatContent')
        .call({
          'targetType': item.targetType.value,
          'targetId': item.targetId,
          'action': restore ? 'restore' : 'remove',
        });
  }
}

class ForumReportsPage extends StatefulWidget {
  const ForumReportsPage({super.key, this.source});

  final ForumReportsSource? source;

  @override
  State<ForumReportsPage> createState() => _ForumReportsPageState();
}

class _ForumReportsPageState extends State<ForumReportsPage> {
  late final ForumReportsSource _source = widget.source ?? ForumReportsSource();
  late Future<List<ForumReportItem>> _items = _source.fetchOpen();
  final Set<String> _busy = {};

  // Block body: an arrow here would hand the Future back to setState.
  void _reload() {
    setState(() {
      _items = _source.fetchOpen();
    });
  }

  Future<void> _decide(ForumReportItem item, {required bool restore}) async {
    final key = _key(item);
    if (_busy.contains(key)) return;
    if (!restore && !await _confirmRemove(item)) return;
    if (!mounted || _busy.contains(key)) return;
    setState(() => _busy.add(key));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _source.moderate(item, restore: restore);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            restore ? 'Restored to Forum.' : 'Removed from Forum.',
          ),
        ),
      );
      _reload();
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(error.message ?? 'Unable to save this decision.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Unable to save this decision.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<bool> _confirmRemove(ForumReportItem item) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Remove this ${_noun(item)}?'),
          content: const Text(
            'It is taken down from Forum for everyone. This cannot be undone from this page.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AdminColors.danger,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Remove'),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final gutter = narrow ? AdminSpacing.md : 28.0;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(gutter, gutter, gutter, 40),
      child: Center(
        child: ConstrainedBox(
          // Same frame as the other portal pages (Activity Logs).
          constraints: const BoxConstraints(maxWidth: 1440),
          child: FutureBuilder<List<ForumReportItem>>(
            future: _items,
            builder: (context, snapshot) {
              final loading = snapshot.connectionState != ConnectionState.done;
              final items = snapshot.data ?? const <ForumReportItem>[];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(loading: loading, onRefresh: _reload),
                  const SizedBox(height: AdminSpacing.md),
                  if (!loading && !snapshot.hasError) ...[
                    _SummaryStrip(items: items),
                    const SizedBox(height: AdminSpacing.md),
                  ],
                  if (loading)
                    const _StatePanel(
                      icon: Icons.hourglass_empty_rounded,
                      title: 'Loading reports',
                      child: Padding(
                        padding: EdgeInsets.only(top: AdminSpacing.sm),
                        child: LinearProgressIndicator(),
                      ),
                    )
                  else if (snapshot.hasError)
                    _StatePanel(
                      icon: Icons.error_outline_rounded,
                      title: 'Unable to load reports',
                      message: 'Check your connection and try again.',
                      child: Padding(
                        padding: const EdgeInsets.only(top: AdminSpacing.sm),
                        child: OutlinedButton.icon(
                          onPressed: _reload,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Try again'),
                        ),
                      ),
                    )
                  else if (items.isEmpty)
                    const _StatePanel(
                      icon: Icons.verified_outlined,
                      title: 'No open reports',
                      message: 'Forum is all clear.',
                    )
                  else
                    for (final item in items) ...[
                      _ReportCard(
                        item: item,
                        busy: _busy.contains(_key(item)),
                        onRestore: () => _decide(item, restore: true),
                        onRemove: () => _decide(item, restore: false),
                      ),
                      if (item != items.last)
                        const SizedBox(height: AdminSpacing.md),
                    ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

String _key(ForumReportItem item) =>
    '${item.targetType.value}_${item.targetId}';

String _noun(ForumReportItem item) =>
    item.targetType == SecretChatReportTarget.post ? 'post' : 'reply';

bool _isUrgent(ForumReportItem item) =>
    item.reasons.contains(SecretChatReportReason.selfHarmConcern.value);

/// Every container on this page: white, 1px border, 10px corners.
BoxDecoration _panel({Color border = AdminColors.border}) => BoxDecoration(
  color: AdminColors.surface,
  borderRadius: BorderRadius.circular(10),
  border: Border.all(color: border),
);

class _Header extends StatelessWidget {
  const _Header({required this.loading, required this.onRefresh});

  final bool loading;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            'Posts and replies students reported in Forum. Items reported by 3 different students are hidden until you decide.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        const SizedBox(width: AdminSpacing.sm),
        IconButton(
          tooltip: 'Refresh reports',
          onPressed: loading ? null : onRefresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    );
  }
}

/// Four equal tiles; two per row on narrow screens.
class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({required this.items});

  final List<ForumReportItem> items;

  @override
  Widget build(BuildContext context) {
    final hidden = items.where((item) => item.isHidden).length;
    final tiles = [
      (Icons.flag_outlined, '${items.length}', 'Open reports', AdminColors.ink),
      (
        Icons.visibility_off_outlined,
        '$hidden',
        'Hidden for review',
        AdminColors.amberFg,
      ),
      (
        Icons.health_and_safety_outlined,
        '${items.where(_isUrgent).length}',
        'Safety concerns',
        AdminColors.redFg,
      ),
      (
        Icons.visibility_outlined,
        '${items.length - hidden}',
        'Still visible',
        AdminColors.greenFg,
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final perRow = box.maxWidth < 620 ? 2 : 4;
        final width = (box.maxWidth - (perRow - 1) * AdminSpacing.sm) / perRow;
        return Wrap(
          spacing: AdminSpacing.sm,
          runSpacing: AdminSpacing.sm,
          children: [
            for (final tile in tiles)
              Container(
                width: width,
                padding: const EdgeInsets.all(AdminSpacing.md),
                decoration: _panel(),
                child: Row(
                  children: [
                    Icon(tile.$1, size: 20, color: tile.$4),
                    const SizedBox(width: AdminSpacing.sm),
                    Text(
                      tile.$2,
                      style: TextStyle(
                        fontSize: 22,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: tile.$4,
                      ),
                    ),
                    const SizedBox(width: AdminSpacing.xs),
                    Expanded(
                      child: Text(
                        tile.$3,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AdminColors.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.item,
    required this.busy,
    required this.onRestore,
    required this.onRemove,
  });

  final ForumReportItem item;
  final bool busy;
  final VoidCallback onRestore;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final urgent = _isUrgent(item);
    final reasons = {
      for (final value in item.reasons)
        SecretChatReportReason.values
            .firstWhere(
              (reason) => reason.value == value,
              orElse: () => SecretChatReportReason.other,
            )
            .label,
    };
    return Container(
      decoration: _panel(),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(AdminSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: AdminSpacing.xs,
                      runSpacing: AdminSpacing.xs,
                      children: [
                        _Pill(
                          icon: item.targetType == SecretChatReportTarget.post
                              ? Icons.article_outlined
                              : Icons.mode_comment_outlined,
                          label: item.targetType == SecretChatReportTarget.post
                              ? 'Post'
                              : 'Reply',
                          background: AdminColors.neutralBg,
                          foreground: AdminColors.neutralFg,
                        ),
                        _Pill(
                          icon: item.isHidden
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          label: item.isHidden
                              ? 'Hidden for review'
                              : 'Visible',
                          background: item.isHidden
                              ? AdminColors.amberBg
                              : AdminColors.greenBg,
                          foreground: item.isHidden
                              ? AdminColors.amberFg
                              : AdminColors.greenFg,
                        ),
                        _Pill(
                          icon: Icons.flag_outlined,
                          label:
                              '${item.reportCount} report${item.reportCount == 1 ? '' : 's'}',
                          background: AdminColors.blueBg,
                          foreground: AdminColors.blueFg,
                        ),
                        if (urgent)
                          const _Pill(
                            icon: Icons.health_and_safety_outlined,
                            label: 'Safety concern',
                            background: AdminColors.redBg,
                            foreground: AdminColors.redFg,
                          ),
                      ],
                    ),
                    const SizedBox(height: AdminSpacing.sm),
                    Container(
                      padding: const EdgeInsets.all(AdminSpacing.sm),
                      decoration: BoxDecoration(
                        color: AdminColors.canvas,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        item.preview.isEmpty ? '(No text)' : item.preview,
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AdminColors.ink,
                          fontSize: 14.5,
                          height: 1.45,
                        ),
                      ),
                    ),
                    const SizedBox(height: AdminSpacing.sm),
                    _DetailRow(
                      label: 'Reasons',
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final reason in reasons)
                            _Pill(
                              label: reason,
                              wrap: true,
                              background: AdminColors.surfaceMuted,
                              foreground: AdminColors.ink,
                            ),
                        ],
                      ),
                    ),
                    if (item.latestDetails.isNotEmpty) ...[
                      const SizedBox(height: AdminSpacing.xs),
                      _DetailRow(
                        label: 'Latest note',
                        child: Text(
                          item.latestDetails,
                          style: const TextStyle(
                            color: AdminColors.ink,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1, color: AdminColors.border),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AdminSpacing.md,
                  vertical: AdminSpacing.sm,
                ),
                child: busy
                    ? const Align(
                        alignment: Alignment.centerRight,
                        child: SizedBox(
                          height: 40,
                          child: Center(
                            child: SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        ),
                      )
                    : _Actions(onRestore: onRestore, onRemove: onRemove),
              ),
            ],
          ),
          // Same container for every card; urgency is a 4px stripe.
          if (urgent)
            const Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 4,
              child: ColoredBox(color: AdminColors.redBorder),
            ),
        ],
      ),
    );
  }
}

/// Restore and Remove, the same size; full width side by side when narrow.
class _Actions extends StatelessWidget {
  const _Actions({required this.onRestore, required this.onRemove});

  final VoidCallback onRestore;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    const size = Size(132, 40);
    final restore = OutlinedButton.icon(
      onPressed: onRestore,
      style: OutlinedButton.styleFrom(minimumSize: size),
      icon: const Icon(Icons.undo_rounded, size: 18),
      label: const Text('Restore'),
    );
    final remove = FilledButton.icon(
      onPressed: onRemove,
      style: FilledButton.styleFrom(
        minimumSize: size,
        backgroundColor: AdminColors.danger,
      ),
      icon: const Icon(Icons.delete_outline_rounded, size: 18),
      label: const Text('Remove'),
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < 360) {
          return Row(
            children: [
              Expanded(child: restore),
              const SizedBox(width: AdminSpacing.xs),
              Expanded(child: remove),
            ],
          );
        }
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            restore,
            const SizedBox(width: AdminSpacing.xs),
            remove,
          ],
        );
      },
    );
  }
}

/// Label column of fixed width so every value starts on the same line.
class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 92,
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              label,
              style: const TextStyle(
                color: AdminColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
    this.wrap = false,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;

  /// Reasons wrap to a second line instead of being cut off on phones.
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              overflow: wrap ? TextOverflow.visible : TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Loading, empty and error states share the card container.
class _StatePanel extends StatelessWidget {
  const _StatePanel({
    required this.icon,
    required this.title,
    this.message,
    this.child,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AdminSpacing.lg),
      decoration: _panel(),
      child: Column(
        children: [
          Icon(icon, size: 32, color: AdminColors.muted),
          const SizedBox(height: AdminSpacing.xs),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AdminColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 4),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AdminColors.muted),
            ),
          ],
          ?child,
        ],
      ),
    );
  }
}

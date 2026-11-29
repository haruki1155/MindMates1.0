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

  void _reload() => setState(() => _items = _source.fetchOpen());

  Future<void> _decide(ForumReportItem item, {required bool restore}) async {
    final key = '${item.targetType.value}_${item.targetId}';
    setState(() => _busy.add(key));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _source.moderate(item, restore: restore);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            restore ? 'Restored to Secret Chat.' : 'Removed from Secret Chat.',
          ),
        ),
      );
      _reload();
    } on FirebaseFunctionsException catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(error.message ?? 'Unable to save this decision.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 40),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Posts and replies students reported in Secret Chat. '
                      'Items reported by 3 different students are hidden until you decide.',
                      style: TextStyle(color: AdminColors.muted),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh',
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FutureBuilder<List<ForumReportItem>>(
                future: _items,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError) {
                    return _Notice(
                      icon: Icons.error_outline_rounded,
                      message: 'Unable to load reports.',
                      action: TextButton(
                        onPressed: _reload,
                        child: const Text('Try again'),
                      ),
                    );
                  }
                  final items = snapshot.data ?? const [];
                  if (items.isEmpty) {
                    return const _Notice(
                      icon: Icons.verified_outlined,
                      message: 'No open reports. Secret Chat is all clear.',
                    );
                  }
                  return Column(
                    children: [
                      for (final item in items)
                        _ReportCard(
                          item: item,
                          busy: _busy.contains(
                            '${item.targetType.value}_${item.targetId}',
                          ),
                          onRestore: () => _decide(item, restore: true),
                          onRemove: () => _decide(item, restore: false),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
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
    final reasons = item.reasons
        .map(
          (value) => SecretChatReportReason.values
              .firstWhere(
                (reason) => reason.value == value,
                orElse: () => SecretChatReportReason.other,
              )
              .label,
        )
        .toSet();
    final urgent = item.reasons.contains(
      SecretChatReportReason.selfHarmConcern.value,
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AdminColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: urgent ? AdminColors.redBorder : AdminColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Chip(
                item.targetType == SecretChatReportTarget.post
                    ? 'Post'
                    : 'Reply',
                AdminColors.neutralBg,
                AdminColors.neutralFg,
              ),
              _Chip(
                item.isHidden ? 'Hidden for review' : 'Visible',
                item.isHidden ? AdminColors.amberBg : AdminColors.greenBg,
                item.isHidden ? AdminColors.amberFg : AdminColors.greenFg,
              ),
              _Chip(
                '${item.reportCount} report${item.reportCount == 1 ? '' : 's'}',
                AdminColors.blueBg,
                AdminColors.blueFg,
              ),
              if (urgent)
                const _Chip(
                  'Safety concern',
                  AdminColors.redBg,
                  AdminColors.redFg,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            item.preview.isEmpty ? '(No text)' : item.preview,
            style: const TextStyle(
              color: AdminColors.ink,
              fontSize: 15,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Reasons: ${reasons.join(', ')}',
            style: const TextStyle(color: AdminColors.muted, fontSize: 12),
          ),
          if (item.latestDetails.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Latest note: ${item.latestDetails}',
                style: const TextStyle(color: AdminColors.muted, fontSize: 12),
              ),
            ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (busy)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else ...[
                OutlinedButton(
                  onPressed: onRestore,
                  child: const Text('Restore'),
                ),
                FilledButton(
                  onPressed: onRemove,
                  style: FilledButton.styleFrom(
                    backgroundColor: AdminColors.danger,
                  ),
                  child: const Text('Remove'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, this.background, this.foreground);

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.message, this.action});

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Center(
        child: Column(
          children: [
            Icon(icon, color: AdminColors.muted, size: 32),
            const SizedBox(height: 8),
            Text(message, style: const TextStyle(color: AdminColors.muted)),
            ?action,
          ],
        ),
      ),
    );
  }
}

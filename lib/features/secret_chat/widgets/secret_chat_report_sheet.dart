import 'package:flutter/material.dart';

import '../../../models/secret_chat_model.dart';
import 'secret_chat_background.dart';

typedef ReportSecretChatContent =
    Future<void> Function({
      required SecretChatReportTarget target,
      required String targetId,
      required SecretChatReportReason reason,
      String details,
    });

/// Asks for a reason, sends the report and tells the user what happens next.
/// Returns true when the report was sent, so the caller can hide the item.
Future<bool> reportSecretChatItem(
  BuildContext context, {
  required SecretChatReportTarget target,
  required String targetId,
  required ReportSecretChatContent onReport,
}) async {
  final draft = await showModalBottomSheet<_ReportDraft>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _ReportSheet(target: target),
  );
  if (draft == null || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await onReport(
      target: target,
      targetId: targetId,
      reason: draft.reason,
      details: draft.details,
    );
  } catch (error) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error.toString())));
    return false;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          draft.reason == SecretChatReportReason.selfHarmConcern
              ? 'Thanks for looking out. PACC will review this. If someone is in danger now, use MindAid or contact PACC.'
              : "Thanks for reporting. You won't see this anymore, and PACC will review it.",
        ),
      ),
    );
  return true;
}

class _ReportDraft {
  const _ReportDraft(this.reason, this.details);

  final SecretChatReportReason reason;
  final String details;
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({required this.target});

  final SecretChatReportTarget target;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _details = TextEditingController();
  SecretChatReportReason? _reason;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final noun = widget.target == SecretChatReportTarget.post
        ? 'post'
        : 'reply';
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: SecretChatPalette.divider,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Report this $noun',
                style: const TextStyle(
                  color: SecretChatPalette.text,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Your report is anonymous. The author is never told who reported it.',
                style: TextStyle(color: SecretChatPalette.muted, fontSize: 12),
              ),
              const SizedBox(height: 8),
              RadioGroup<SecretChatReportReason>(
                groupValue: _reason,
                onChanged: (value) => setState(() => _reason = value),
                child: Column(
                  children: [
                    for (final reason in SecretChatReportReason.values)
                      RadioListTile<SecretChatReportReason>(
                        value: reason,
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        activeColor: SecretChatPalette.gold,
                        title: Text(reason.label),
                      ),
                  ],
                ),
              ),
              TextField(
                controller: _details,
                maxLength: 300,
                minLines: 1,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Add details (optional)',
                  filled: true,
                  fillColor: SecretChatPalette.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _reason == null
                      ? null
                      : () => Navigator.pop(
                          context,
                          _ReportDraft(_reason!, _details.text.trim()),
                        ),
                  style: FilledButton.styleFrom(
                    backgroundColor: SecretChatPalette.sun,
                    foregroundColor: SecretChatPalette.text,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text('Send report'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

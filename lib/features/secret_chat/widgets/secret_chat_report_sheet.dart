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

/// Asks for a reason, submits the report with an in-sheet loading indicator,
/// and shows a clear confirmation snackbar when the report succeeds.
/// Returns true when the report was sent, so the caller can hide the item.
Future<bool> reportSecretChatItem(
  BuildContext context, {
  required SecretChatReportTarget target,
  required String targetId,
  required ReportSecretChatContent onReport,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final submittedReason = await showModalBottomSheet<SecretChatReportReason>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _ReportSheet(
      target: target,
      targetId: targetId,
      onReport: onReport,
    ),
  );
  if (submittedReason == null) return false;
  final noun = target == SecretChatReportTarget.post ? 'post' : 'reply';
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        content: Row(
          children: [
            const Icon(
              Icons.check_circle_outline_rounded,
              color: Color(0xFFFFD95A),
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                submittedReason == SecretChatReportReason.selfHarmConcern
                    ? 'Report submitted. Thanks for looking out — PACC will review this. If someone is in danger now, use MindAid or contact PACC.'
                    : "Report submitted. This $noun is hidden for you and PACC will review it.",
              ),
            ),
          ],
        ),
      ),
    );
  return true;
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.target,
    required this.targetId,
    required this.onReport,
  });

  final SecretChatReportTarget target;
  final String targetId;
  final ReportSecretChatContent onReport;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _details = TextEditingController();
  SecretChatReportReason? _reason;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reason;
    if (reason == null || _isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      await widget.onReport(
        target: widget.target,
        targetId: widget.targetId,
        reason: reason,
        details: _details.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(reason);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final noun = widget.target == SecretChatReportTarget.post
        ? 'post'
        : 'reply';
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;
    return PopScope(
      canPop: !_isSubmitting,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_isSubmitting)
                  const ClipRRect(
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(22),
                    ),
                    child: LinearProgressIndicator(
                      key: Key('forum_report_loading_bar'),
                      minHeight: 3,
                      color: SecretChatPalette.gold,
                      backgroundColor: SecretChatPalette.background,
                    ),
                  ),
                Flexible(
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
                          style: TextStyle(
                            color: SecretChatPalette.muted,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        IgnorePointer(
                          ignoring: _isSubmitting,
                          child: Opacity(
                            opacity: _isSubmitting ? 0.6 : 1,
                            child: RadioGroup<SecretChatReportReason>(
                              groupValue: _reason,
                              onChanged: (value) => setState(() {
                                _reason = value;
                                _errorMessage = null;
                              }),
                              child: Column(
                                children: [
                                  for (final reason
                                      in SecretChatReportReason.values)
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
                          ),
                        ),
                        TextField(
                          controller: _details,
                          enabled: !_isSubmitting,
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
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFEBEE),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  size: 18,
                                  color: Colors.redAccent,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: const TextStyle(
                                      color: Color(0xFFB91C1C),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _reason == null || _isSubmitting
                                ? null
                                : _submit,
                            style: FilledButton.styleFrom(
                              backgroundColor: SecretChatPalette.sun,
                              foregroundColor: SecretChatPalette.text,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              textStyle: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            icon: _isSubmitting
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.flag_outlined, size: 18),
                            label: Text(
                              _isSubmitting
                                  ? 'Sending report...'
                                  : 'Send report',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

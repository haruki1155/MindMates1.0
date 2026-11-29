import 'package:flutter/material.dart';

import '../domain/forum_live_check.dart';

import '../../../models/secret_chat_model.dart';
import '../../../providers/secret_chat_provider.dart';
import '../domain/secret_chat_safety_validator.dart';
import '../widgets/secret_chat_background.dart';
import '../widgets/secret_chat_post_card.dart';
import '../widgets/secret_chat_avatar.dart';
import '../widgets/secret_chat_report_sheet.dart';

class SecretChatThreadScreen extends StatefulWidget {
  const SecretChatThreadScreen({
    super.key,
    required this.post,
    required this.categoryColor,
    required this.fetchComments,
    required this.addComment,
    required this.onToggleLike,
    required this.onToggleSave,
    this.onCheckText,
    this.onDeletePost,
    this.onDeleteComment,
    this.onReport,
    this.postUpdates,
    this.lookupPost,
  });

  final SecretChatModel post;
  final Color categoryColor;
  final Future<List<SecretChatComment>> Function(String postId) fetchComments;
  final Future<SecretChatComment?> Function({
    required String postId,
    required String message,
  })
  addComment;
  final ValueChanged<String> onToggleLike;
  final ValueChanged<String> onToggleSave;
  final Future<void> Function(String postId)? onDeletePost;
  final Future<void> Function(SecretChatComment comment)? onDeleteComment;
  final ReportSecretChatContent? onReport;

  /// Fires when the feed's copy of the post changes (likes, saves, replies),
  /// so the thread never shows the stale snapshot it was opened with.
  final Listenable? postUpdates;
  final SecretChatModel? Function(String postId)? lookupPost;

  /// Server check of a reply draft while typing.
  final CheckForumText? onCheckText;

  @override
  State<SecretChatThreadScreen> createState() => _SecretChatThreadScreenState();
}

class _SecretChatThreadScreenState extends State<SecretChatThreadScreen> {
  final _controller = TextEditingController();
  final _replyFocus = FocusNode();
  final _scroll = ScrollController();
  final _validator = const SecretChatSafetyValidator();
  late final _liveCheck = ForumLiveCheck(widget.onCheckText, (result) {
    if (mounted) setState(() => _validation = result);
  });
  List<SecretChatComment> _comments = [];
  bool _isLoadingComments = true;
  bool _commentsFailed = false;
  SecretChatValidationResult? _validation;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  @override
  void dispose() {
    _liveCheck.dispose();
    _controller.dispose();
    _replyFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  SecretChatModel get _post =>
      widget.lookupPost?.call(widget.post.id) ?? widget.post;

  @override
  Widget build(BuildContext context) {
    final updates = widget.postUpdates;
    if (updates == null) return _buildThread(context);
    return ListenableBuilder(
      listenable: updates,
      builder: (context, _) => _buildThread(context),
    );
  }

  Widget _buildThread(BuildContext context) {
    final post = _post;
    return Scaffold(
      backgroundColor: SecretChatPalette.background,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: Text(
          post.openForumTopicEnum != null
              ? 'Open Forum · ${post.openForumTopicEnum!.label}'
              : 'Forum Thread',
        ),
        backgroundColor: SecretChatPalette.sun,
        foregroundColor: SecretChatPalette.text,
        elevation: 0,
      ),
      body: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              controller: _scroll,
              physics: const BouncingScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 12, 0),
                    sliver: SliverToBoxAdapter(
                      child: SecretChatPostCard(
                        post: post,
                        index: 0,
                        categoryColor: widget.categoryColor,
                        surface: false,
                        showThreadLine: _comments.isNotEmpty,
                        onLike: () => widget.onToggleLike(post.id),
                        onSave: () => widget.onToggleSave(post.id),
                        onComments: _focusReply,
                        onDelete: post.isMine && widget.onDeletePost != null
                            ? _confirmDeletePost
                            : null,
                        onReport: widget.onReport == null
                            ? null
                            : () =>
                                  _report(SecretChatReportTarget.post, post.id),
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: _ThreadSafetyNotice()),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 2),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Replies',
                              style: TextStyle(
                                color: SecretChatPalette.text,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          if (!_isLoadingComments && !_commentsFailed)
                            Text(
                              '${_comments.length}',
                              style: const TextStyle(
                                color: SecretChatPalette.muted,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Builder(
                    builder: (context) {
                      if (_isLoadingComments) {
                        return const SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (_commentsFailed) {
                        return SliverFillRemaining(
                          hasScrollBody: false,
                          child: _ThreadMessage(
                            title: 'Unable to load replies',
                            message: 'Please try opening this thread again.',
                            actionLabel: 'Retry',
                            onAction: _refreshComments,
                          ),
                        );
                      }
                      if (_comments.isEmpty) {
                        return const SliverFillRemaining(
                          hasScrollBody: false,
                          child: _ThreadMessage(
                            title: 'No replies yet',
                            message:
                                'Be the first to respond with support or encouragement.',
                          ),
                        );
                      }
                      return SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 12, 18),
                        sliver: SliverList.builder(
                          itemCount: _comments.length,
                          itemBuilder: (context, index) {
                            final comment = _comments[index];
                            return _CommentTile(
                              comment: comment,
                              showThreadLine: index < _comments.length - 1,
                              onDelete:
                                  comment.isMine &&
                                      !comment.isPending &&
                                      widget.onDeleteComment != null
                                  ? () => _confirmDeleteComment(comment)
                                  : null,
                              onReport:
                                  !comment.isMine && widget.onReport != null
                                  ? () => _report(
                                      SecretChatReportTarget.comment,
                                      comment.id,
                                    )
                                  : null,
                            );
                          },
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: _ReplyComposer(
                controller: _controller,
                focusNode: _replyFocus,
                validation: _validation,
                isSending: _isSending,
                onChanged: _validateReply,
                onSend: _sendReply,
              ),
            ),
          ],
        ),
    );
  }

  Future<void> _confirmDeletePost() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this post?'),
        content: const Text(
          'This permanently removes the post and its replies from Forum.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.onDeletePost?.call(widget.post.id);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  void _focusReply() {
    _replyFocus.requestFocus();
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _report(SecretChatReportTarget target, String targetId) async {
    final onReport = widget.onReport;
    if (onReport == null) return;
    final sent = await reportSecretChatItem(
      context,
      target: target,
      targetId: targetId,
      onReport: onReport,
    );
    if (!sent || !mounted) return;
    if (target == SecretChatReportTarget.post) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _comments = [
          for (final comment in _comments)
            if (comment.id != targetId) comment,
        ];
      });
    }
  }

  Future<void> _confirmDeleteComment(SecretChatComment comment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this reply?'),
        content: const Text('This permanently removes your reply.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.onDeleteComment?.call(comment);
      if (!mounted) return;
      setState(() {
        _comments = [
          for (final item in _comments)
            if (item.id != comment.id) item,
        ];
      });
      _showReplyMessage('Reply deleted.');
    } catch (error) {
      _showReplyMessage(error.toString());
    }
  }

  void _refreshComments() {
    _loadComments();
  }

  Future<void> _loadComments() async {
    if (mounted) {
      setState(() {
        _isLoadingComments = true;
        _commentsFailed = false;
      });
    }
    try {
      final comments = await widget.fetchComments(widget.post.id);
      if (mounted) {
        setState(() {
          _comments = comments;
          _isLoadingComments = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingComments = false;
          _commentsFailed = true;
        });
      }
    }
  }

  void _validateReply(String value) {
    if (value.trim().isEmpty) {
      setState(() => _validation = null);
      return;
    }
    final local = _validator.validateComment(value);
    setState(() => _validation = local);
    if (local.isAllowed) _liveCheck.schedule(value);
  }

  Future<void> _sendReply() async {
    final message = _controller.text.trim();
    if (message.isEmpty) return;
    final validation = _validator.validateComment(message);
    if (!validation.isAllowed) {
      setState(() => _validation = validation);
      _showReplyMessage(validation.message);
      return;
    }

    final optimistic = SecretChatComment(
      id: 'pending_${DateTime.now().microsecondsSinceEpoch}',
      postId: widget.post.id,
      message: message,
      createdAt: DateTime.now(),
      isMine: true,
      isPending: true,
    );
    setState(() {
      _isSending = true;
      _comments = [..._comments, optimistic];
      _controller.clear();
      _validation = null;
    });
    try {
      final saved = await widget.addComment(
        postId: widget.post.id,
        message: message,
      );
      if (!mounted) return;
      setState(() {
        _comments = [
          for (final comment in _comments)
            if (comment.id == optimistic.id)
              // The saved id lets the author delete the reply right away.
              (saved ?? comment).copyWith(isPending: false)
            else
              comment,
        ];
      });
      _showReplyMessage('Reply posted anonymously.');
    } on SecretChatValidationException catch (error) {
      _restoreDraft(optimistic.id, message, error.result);
      _showReplyMessage(error.result.message);
    } on SecretChatActionException catch (error) {
      _restoreDraft(
        optimistic.id,
        message,
        SecretChatValidationResult(
          code: SecretChatValidationCode.unsafe,
          message: error.message,
        ),
      );
      _showReplyMessage(error.message);
    } catch (_) {
      const failure = 'Unable to send this reply. Please try again.';
      _restoreDraft(
        optimistic.id,
        message,
        const SecretChatValidationResult(
          code: SecretChatValidationCode.unsafe,
          message: failure,
        ),
      );
      _showReplyMessage(failure);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  /// A reply that was not saved leaves the thread and goes back into the box.
  void _restoreDraft(
    String optimisticId,
    String message,
    SecretChatValidationResult result,
  ) {
    if (!mounted) return;
    setState(() {
      _comments = [
        for (final comment in _comments)
          if (comment.id != optimisticId) comment,
      ];
      if (_controller.text.isEmpty) {
        _controller.text = message;
        _controller.selection = TextSelection.collapsed(offset: message.length);
      }
      _validation = result;
    });
  }

  void _showReplyMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ThreadSafetyNotice extends StatelessWidget {
  const _ThreadSafetyNotice();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(20, 2, 20, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, size: 16, color: SecretChatPalette.muted),
          SizedBox(width: 6),
          Expanded(
            child: Text(
              'Keep replies respectful and protect personal information.',
              style: TextStyle(
                color: SecretChatPalette.muted,
                fontSize: 12,
                height: 1.25,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    required this.showThreadLine,
    this.onDelete,
    this.onReport,
  });

  final SecretChatComment comment;
  final bool showThreadLine;
  final VoidCallback? onDelete;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 40,
            child: Column(
              children: [
                const SizedBox(height: 10),
                SecretChatAvatar(
                  alias: comment.authorAlias,
                  photoUrl: comment.authorPhotoUrl,
                  radius: 16,
                ),
                if (showThreadLine)
                  const Expanded(child: SecretChatThreadLine()),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          comment.authorAlias,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: SecretChatPalette.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      Text(
                        '  ·  ${secretChatTimeAgo(comment.createdAt)}',
                        style: const TextStyle(
                          color: SecretChatPalette.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      if (comment.isPending)
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox.square(
                            dimension: 12,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      else if (onDelete != null || onReport != null)
                        SecretChatItemMenu(
                          tooltip: 'Reply options',
                          deleteLabel: onDelete != null ? 'Delete reply' : null,
                          reportLabel: onReport != null ? 'Report reply' : null,
                          onDelete: onDelete,
                          onReport: onReport,
                        )
                      else
                        const SizedBox(height: 40),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      comment.message,
                      style: const TextStyle(
                        color: SecretChatPalette.text,
                        fontSize: 14,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (comment.hasFailed) ...[
                    const SizedBox(height: 6),
                    const Text(
                      'Not sent. Copy the message and try again.',
                      style: TextStyle(color: Color(0xFFB45309), fontSize: 10),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReplyComposer extends StatelessWidget {
  const _ReplyComposer({
    required this.controller,
    required this.focusNode,
    required this.validation,
    required this.isSending,
    required this.onChanged,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final SecretChatValidationResult? validation;
  final bool isSending;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final canSend = !isSending && controller.text.trim().isNotEmpty;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 14,
            offset: Offset(0, -5),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isSending)
            const LinearProgressIndicator(
              key: Key('forum_reply_loading_bar'),
              minHeight: 2.5,
              color: SecretChatPalette.gold,
              backgroundColor: SecretChatPalette.background,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        readOnly: isSending,
                        minLines: 1,
                        maxLines: 3,
                        maxLength: SecretChatSafetyValidator.commentMaxLength,
                        onChanged: onChanged,
                        decoration: InputDecoration(
                          counterText: '',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          hintText: isSending
                              ? 'Sending reply...'
                              : 'Reply anonymously...',
                          filled: true,
                          fillColor: SecretChatPalette.background,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    IconButton.filled(
                      tooltip: isSending
                          ? 'Sending reply...'
                          : 'Send anonymous reply',
                      onPressed: canSend && !blocksPublishing(validation)
                          ? onSend
                          : null,
                      icon: isSending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_rounded),
                      style: IconButton.styleFrom(
                        backgroundColor: SecretChatPalette.sun,
                        foregroundColor: SecretChatPalette.text,
                      ),
                    ),
                  ],
                ),
                if (isSending) ...[
                  const SizedBox(height: 6),
                  const Row(
                    children: [
                      SizedBox.square(
                        dimension: 12,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Sending reply...',
                        style: TextStyle(
                          color: SecretChatPalette.muted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
                if (validation != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    validation!.message,
                    style: TextStyle(
                      color: validation!.isAllowed
                          ? const Color(0xFF167A56)
                          : const Color(0xFFB45309),
                      fontSize: 12,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThreadMessage extends StatelessWidget {
  const _ThreadMessage({
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: SecretChatPalette.text,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: SecretChatPalette.muted,
                fontSize: 13,
                height: 1.35,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

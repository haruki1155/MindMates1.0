import 'package:flutter/material.dart';

import '../../../models/secret_chat_model.dart';
import 'secret_chat_background.dart';
import 'secret_chat_avatar.dart';

/// Threads-style post: avatar column on the left (with an optional line that
/// joins the post to its replies), then name, time, text and actions.
class SecretChatPostCard extends StatelessWidget {
  const SecretChatPostCard({
    super.key,
    required this.post,
    required this.index,
    required this.categoryColor,
    required this.onLike,
    required this.onSave,
    required this.onComments,
    this.onRetry,
    this.onDelete,
    this.onReport,
    this.surface = true,
    this.showThreadLine = false,
  });

  final SecretChatModel post;
  final int index;
  final Color categoryColor;
  final VoidCallback onLike;
  final VoidCallback onSave;
  final VoidCallback onComments;
  final VoidCallback? onRetry;
  final VoidCallback? onDelete;
  final VoidCallback? onReport;

  /// Feed items sit on a soft white surface; the thread shows the post flat.
  final bool surface;
  final bool showThreadLine;

  @override
  Widget build(BuildContext context) {
    final content = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              SecretChatAvatar(
                alias: post.authorAlias,
                photoUrl: post.authorPhotoUrl,
                radius: 20,
              ),
              if (showThreadLine) const Expanded(child: SecretChatThreadLine()),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(child: _body(context)),
        ],
      ),
    );

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 300 + (index.clamp(0, 8) * 45)),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, (1 - value) * 16),
            child: child,
          ),
        );
      },
      child: surface
          ? Container(
              padding: const EdgeInsets.fromLTRB(14, 14, 6, 8),
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(240),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: SecretChatPalette.divider),
              ),
              child: content,
            )
          : Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 0, 0),
              child: content,
            ),
    );
  }

  Widget _body(BuildContext context) {
    final canDelete = post.isMine && onDelete != null;
    final canReport = !post.isMine && onReport != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                post.authorAlias,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: SecretChatPalette.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Text(
              '  ·  ${secretChatTimeAgo(post.createdAt)}',
              style: const TextStyle(
                color: SecretChatPalette.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            if (post.isPending)
              const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else if (canDelete || canReport)
              SecretChatItemMenu(
                tooltip: 'Post options',
                deleteLabel: canDelete ? 'Delete post' : null,
                reportLabel: canReport ? 'Report post' : null,
                onDelete: onDelete,
                onReport: onReport,
              )
            else
              const SizedBox(height: 40),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            if (post.openForumTopicEnum != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: post.openForumTopicEnum!.color.withAlpha(85),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: post.openForumTopicEnum!.color.withAlpha(160),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      post.openForumTopicEnum!.icon,
                      size: 11,
                      color: SecretChatPalette.text,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Open Forum · ${post.openForumTopicEnum!.label}',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: SecretChatPalette.text,
                      ),
                    ),
                  ],
                ),
              ),
            for (final category in post.categoryList)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: category == post.primaryCategory
                      ? categoryColor.withAlpha(70)
                      : SecretChatPalette.background,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  category,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Text(
            post.message,
            style: const TextStyle(
              color: SecretChatPalette.text,
              fontSize: 14.5,
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        if (post.hasFailed)
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Not synced. Retry post'),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              foregroundColor: const Color(0xFFB45309),
              textStyle: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        const SizedBox(height: 4),
        // Wraps instead of overflowing on narrow phones with large text.
        Wrap(
          spacing: 10,
          children: [
            _Action(
              icon: post.isLiked
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              label: secretChatCount(post.likeCount),
              tooltip: post.isLiked ? 'Unlike' : 'Like',
              isActive: post.isLiked,
              onTap: onLike,
            ),
            _Action(
              icon: Icons.mode_comment_outlined,
              label: secretChatCount(post.commentCount),
              tooltip: 'Reply',
              isActive: false,
              onTap: onComments,
            ),
            _Action(
              icon: post.isSaved
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              tooltip: post.isSaved ? 'Remove from saved' : 'Save',
              isActive: post.isSaved,
              onTap: onSave,
            ),
          ],
        ),
      ],
    );
  }
}

/// The thin vertical line that joins a post to its replies.
class SecretChatThreadLine extends StatelessWidget {
  const SecretChatThreadLine({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        width: 2,
        decoration: BoxDecoration(
          color: SecretChatPalette.divider,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// The ⋯ menu on posts and replies: Delete for your own, Report for others'.
class SecretChatItemMenu extends StatelessWidget {
  const SecretChatItemMenu({
    super.key,
    required this.tooltip,
    this.deleteLabel,
    this.reportLabel,
    this.onDelete,
    this.onReport,
  });

  final String tooltip;
  final String? deleteLabel;
  final String? reportLabel;
  final VoidCallback? onDelete;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      tooltip: tooltip,
      icon: const Icon(
        Icons.more_horiz_rounded,
        size: 22,
        color: SecretChatPalette.muted,
      ),
      onSelected: (value) {
        if (value == 'delete') onDelete?.call();
        if (value == 'report') onReport?.call();
      },
      itemBuilder: (context) => [
        if (deleteLabel != null)
          PopupMenuItem(
            value: 'delete',
            child: Row(
              children: [
                const Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.redAccent,
                ),
                const SizedBox(width: 10),
                Text(deleteLabel!),
              ],
            ),
          ),
        if (reportLabel != null)
          PopupMenuItem(
            value: 'report',
            child: Row(
              children: [
                const Icon(Icons.flag_outlined, color: Color(0xFFB45309)),
                const SizedBox(width: 10),
                Text(reportLabel!),
              ],
            ),
          ),
      ],
    );
  }
}

/// 987, 1.2k, 12k, 1.5M.
String secretChatCount(int value) {
  String short(double number) {
    final text = number.toStringAsFixed(number < 10 ? 1 : 0);
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }

  if (value < 1000) return '$value';
  if (value < 1000000) return '${short(value / 1000)}k';
  return '${short(value / 1000000)}M';
}

/// "now", "5m", "3h", "2d", then a short date.
String secretChatTimeAgo(DateTime date, {DateTime? now}) {
  final difference = (now ?? DateTime.now()).difference(date);
  if (difference.inMinutes < 1) return 'now';
  if (difference.inHours < 1) return '${difference.inMinutes}m';
  if (difference.inDays < 1) return '${difference.inHours}h';
  if (difference.inDays < 7) return '${difference.inDays}d';
  const months = [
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
  return '${months[date.month - 1]} ${date.day}';
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.tooltip,
    required this.isActive,
    required this.onTap,
    this.label,
  });

  final IconData icon;
  final String tooltip;
  final String? label;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40, minWidth: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedScale(
                  duration: const Duration(milliseconds: 160),
                  scale: isActive ? 1.12 : 1,
                  child: Icon(
                    icon,
                    color: isActive
                        ? SecretChatPalette.sun
                        : SecretChatPalette.text,
                    size: 22,
                  ),
                ),
                if (label != null) ...[
                  const SizedBox(width: 5),
                  Text(
                    label!,
                    style: const TextStyle(
                      color: SecretChatPalette.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

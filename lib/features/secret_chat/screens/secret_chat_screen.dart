import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/widgets/mindmate_bottom_navigation.dart';
import '../../../models/secret_chat_model.dart';
import '../domain/forum_live_check.dart';
import '../widgets/secret_chat_background.dart';
import '../widgets/secret_chat_compose_sheet.dart';
import '../widgets/secret_chat_header.dart';
import '../widgets/secret_chat_post_card.dart';
import '../widgets/secret_chat_report_sheet.dart';
import 'secret_chat_thread_screen.dart';

typedef CreateSecretPost =
    Future<void> Function({
      required String message,
      required List<String> categories,
      ForumSpace forumSpace,
      OpenForumTopic? openForumTopic,
    });

typedef AddSecretComment =
    Future<SecretChatComment?> Function({
      required String postId,
      required String message,
    });

class SecretChatScreen extends StatefulWidget {
  const SecretChatScreen({
    super.key,
    required this.posts,
    required this.categories,
    required this.selectedFilter,
    required this.savedCount,
    required this.searchQuery,
    required this.isLoading,
    required this.errorMessage,
    required this.canCreate,
    required this.onFilterChanged,
    required this.onSearchChanged,
    required this.onCreatePost,
    required this.onToggleLike,
    required this.onToggleSave,
    required this.onFetchComments,
    required this.onAddComment,
    required this.onRetry,
    this.selectedSpace = ForumSpace.general,
    this.selectedOpenForumTopic,
    this.openForumTopicCounts = const {},
    this.onSpaceChanged,
    this.onSelectOpenForumTopic,
    this.onRefresh,
    this.profileAlias = 'Anonymous',
    this.profilePhotoUrl,
    this.onProfile,
    this.onPostOpened,
    this.onRetryPost,
    this.onDeletePost,
    this.onDeleteComment,
    this.onReport,
    this.postUpdates,
    this.lookupPost,
    this.onCheckText,
  });

  final List<SecretChatModel> posts;
  final List<SecretChatCategory> categories;
  final SecretChatFilter selectedFilter;
  final ForumSpace selectedSpace;
  final OpenForumTopic? selectedOpenForumTopic;
  final Map<OpenForumTopic, int> openForumTopicCounts;
  final int savedCount;
  final String searchQuery;
  final bool isLoading;
  final String? errorMessage;
  final bool canCreate;
  final ValueChanged<SecretChatFilter> onFilterChanged;
  final ValueChanged<ForumSpace>? onSpaceChanged;
  final ValueChanged<OpenForumTopic?>? onSelectOpenForumTopic;
  final ValueChanged<String> onSearchChanged;
  final CreateSecretPost onCreatePost;
  final ValueChanged<String> onToggleLike;
  final ValueChanged<String> onToggleSave;
  final Future<List<SecretChatComment>> Function(String postId) onFetchComments;
  final AddSecretComment onAddComment;
  final VoidCallback onRetry;
  final Future<void> Function()? onRefresh;
  final String profileAlias;
  final String? profilePhotoUrl;
  final VoidCallback? onProfile;
  final Future<void> Function(String postId)? onPostOpened;
  final Future<void> Function(String postId)? onRetryPost;
  final Future<void> Function(String postId)? onDeletePost;
  final Future<void> Function(SecretChatComment comment)? onDeleteComment;
  final ReportSecretChatContent? onReport;
  final Listenable? postUpdates;
  final SecretChatModel? Function(String postId)? lookupPost;

  /// Server check of a draft while typing (posts and comments).
  final CheckForumText? onCheckText;

  @override
  State<SecretChatScreen> createState() => _SecretChatScreenState();
}

class _SecretChatScreenState extends State<SecretChatScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _backgroundController;

  @override
  void initState() {
    super.initState();
    _backgroundController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _backgroundController.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    if (widget.onRefresh != null) {
      await widget.onRefresh!();
    } else {
      widget.onRetry();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOpenForum = widget.selectedSpace == ForumSpace.openForum;
    return Scaffold(
      backgroundColor: SecretChatPalette.background,
      bottomNavigationBar: const MindMateBottomNavigation(
        active: MindMateNavDestination.secretChat,
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: isOpenForum ? 'Post in Open Forum' : 'New Forum post',
        onPressed: widget.canCreate ? _openComposeSheet : _showSignInRequired,
        backgroundColor: SecretChatPalette.sun,
        foregroundColor: SecretChatPalette.text,
        elevation: 5,
        child: const Icon(Icons.edit_rounded),
      ),
      body: Stack(
        children: [
          SecretChatBackground(animation: _backgroundController),
          SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: _handleRefresh,
              color: SecretChatPalette.text,
              backgroundColor: Colors.white,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: SecretChatHeaderDelegate(
                      selectedFilter: widget.selectedFilter,
                      selectedSpace: widget.selectedSpace,
                      savedCount: widget.savedCount,
                      searchQuery: widget.searchQuery,
                      onSearchChanged: widget.onSearchChanged,
                      onFilterChanged: widget.onFilterChanged,
                      onSpaceChanged: widget.onSpaceChanged,
                      onProfile: widget.onProfile,
                      profileAlias: widget.profileAlias,
                      profilePhotoUrl: widget.profilePhotoUrl,
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                    sliver: _buildFeed(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeed() {
    if (widget.isLoading) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (widget.errorMessage != null) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _FeedMessage(
          title: 'Unable to load Forum',
          message: widget.errorMessage!,
          actionLabel: 'Try again',
          onAction: widget.onRetry,
        ),
      );
    }

    if (widget.selectedSpace == ForumSpace.openForum) {
      return _buildOpenForumSliver();
    }

    if (widget.posts.isEmpty) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: _FeedMessage(
          title: 'No thoughts found',
          message: 'No Forum threads yet. Start a wellbeing conversation.',
        ),
      );
    }

    return SliverList.separated(
      itemCount: widget.posts.length + 1,
      separatorBuilder: (_, index) => SizedBox(height: index == 0 ? 14 : 12),
      itemBuilder: (context, index) {
        if (index == 0) {
          return const _PrivacyNotice();
        }
        return _buildPostCard(widget.posts[index - 1], index - 1);
      },
    );
  }

  Widget _buildOpenForumSliver() {
    final activeTopic = widget.selectedOpenForumTopic;
    final headerWidgets = <Widget>[
      if (activeTopic == null) ...[
        _OpenForumHubCard(
          topicCounts: widget.openForumTopicCounts,
          onSelectTopic: (topic) => widget.onSelectOpenForumTopic?.call(topic),
        ),
        if (widget.posts.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'Recent in Open Forum',
            style: TextStyle(
              color: SecretChatPalette.text,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ] else ...[
        _OpenForumTopicBanner(
          topic: activeTopic,
          postCount: widget.posts.length,
          onBackToAll: () => widget.onSelectOpenForumTopic?.call(null),
          onSwitchTopic: (topic) => widget.onSelectOpenForumTopic?.call(topic),
        ),
      ],
    ];

    if (widget.posts.isEmpty) {
      return SliverList(
        delegate: SliverChildListDelegate([
          ...headerWidgets,
          const SizedBox(height: 18),
          _FeedMessage(
            title: activeTopic != null
                ? 'No posts in ${activeTopic.label} yet'
                : 'No Open Forum discussions yet',
            message: activeTopic != null
                ? 'Start a supportive group conversation about ${activeTopic.label.toLowerCase()}.'
                : 'Pick one of the 3 topic rooms above or tap the compose button to start a group thread.',
          ),
        ]),
      );
    }

    return SliverList.separated(
      itemCount: widget.posts.length + 1,
      separatorBuilder: (_, index) => SizedBox(height: index == 0 ? 14 : 12),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: headerWidgets,
          );
        }
        return _buildPostCard(widget.posts[index - 1], index - 1);
      },
    );
  }

  Widget _buildPostCard(SecretChatModel post, int index) {
    return SecretChatPostCard(
      key: ValueKey(post.id),
      post: post,
      index: index,
      categoryColor: _categoryColor(post.primaryCategory),
      onLike: () => widget.onToggleLike(post.id),
      onSave: () => widget.onToggleSave(post.id),
      onComments: () => _openCommentsSheet(post),
      onRetry: post.hasFailed && widget.onRetryPost != null
          ? () => widget.onRetryPost!(post.id)
          : null,
      onDelete: post.isMine && widget.onDeletePost != null
          ? () => _confirmDeletePost(post)
          : null,
      onReport: widget.onReport == null
          ? null
          : () => reportSecretChatItem(
              context,
              target: SecretChatReportTarget.post,
              targetId: post.id,
              onReport: widget.onReport!,
            ),
    );
  }

  Color _categoryColor(String category) {
    return widget.categories
        .firstWhere(
          (item) => item.label == category,
          orElse: () => const SecretChatCategory(
            label: 'Mental Health',
            color: SecretChatPalette.sun,
          ),
        )
        .color;
  }

  Future<void> _openComposeSheet() async {
    final posted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return SecretChatComposeSheet(
          categories: widget.categories,
          initialSpace: widget.selectedSpace,
          initialOpenForumTopic:
              widget.selectedOpenForumTopic ??
              (widget.selectedSpace == ForumSpace.openForum
                  ? OpenForumTopic.values.first
                  : null),
          onSubmit: widget.onCreatePost,
          onCheckText: widget.onCheckText,
        );
      },
    );
    if (posted == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              widget.selectedSpace == ForumSpace.openForum
                  ? 'Posted to Open Forum.'
                  : 'Posted to Forum.',
            ),
          ),
        );
    }
  }

  Future<void> _openCommentsSheet(SecretChatModel post) async {
    final navigation = Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SecretChatThreadScreen(
          post: post,
          categoryColor: _categoryColor(post.primaryCategory),
          fetchComments: widget.onFetchComments,
          addComment: widget.onAddComment,
          onToggleLike: widget.onToggleLike,
          onToggleSave: widget.onToggleSave,
          onDeletePost: widget.onDeletePost,
          onDeleteComment: widget.onDeleteComment,
          onReport: widget.onReport,
          postUpdates: widget.postUpdates,
          lookupPost: widget.lookupPost,
          onCheckText: widget.onCheckText,
        ),
      ),
    );

    // Read tracking is secondary to opening the thread. A slow or failed
    // transaction must not block navigation.
    final onPostOpened = widget.onPostOpened;
    if (onPostOpened != null) {
      unawaited(
        onPostOpened(post.id).catchError((Object error) {
          debugPrint('Unable to record Forum read: $error');
        }),
      );
    }
    await navigation;
  }

  Future<void> _confirmDeletePost(SecretChatModel post) async {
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
      await widget.onDeletePost?.call(post.id);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Forum post deleted.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  void _showSignInRequired() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Please sign in to post in the Forum.')),
    );
  }
}

class _OpenForumHubCard extends StatelessWidget {
  const _OpenForumHubCard({
    required this.topicCounts,
    required this.onSelectTopic,
  });

  final Map<OpenForumTopic, int> topicCounts;
  final ValueChanged<OpenForumTopic> onSelectTopic;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('open_forum_hub'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(
              Icons.groups_rounded,
              size: 18,
              color: SecretChatPalette.text,
            ),
            SizedBox(width: 8),
            Text(
              'Open Forum · Topic Groups',
              style: TextStyle(
                color: SecretChatPalette.text,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'Join focused peer discussions across 3 curated wellness categories.',
          style: TextStyle(
            color: SecretChatPalette.muted,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        for (final topic in OpenForumTopic.values) ...[
          Material(
            color: Colors.white.withAlpha(245),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              key: Key('open_forum_topic_${topic.value}'),
              borderRadius: BorderRadius.circular(16),
              onTap: () => onSelectTopic(topic),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: SecretChatPalette.divider),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: topic.color.withAlpha(75),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        topic.icon,
                        color: SecretChatPalette.text,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            topic.label,
                            style: const TextStyle(
                              color: SecretChatPalette.text,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            topic.description,
                            style: const TextStyle(
                              color: SecretChatPalette.muted,
                              fontSize: 12,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: SecretChatPalette.background,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '${topicCounts[topic] ?? 0} ${(topicCounts[topic] ?? 0) == 1 ? 'post' : 'posts'}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: SecretChatPalette.text,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: SecretChatPalette.muted,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _OpenForumTopicBanner extends StatelessWidget {
  const _OpenForumTopicBanner({
    required this.topic,
    required this.postCount,
    required this.onBackToAll,
    required this.onSwitchTopic,
  });

  final OpenForumTopic topic;
  final int postCount;
  final VoidCallback onBackToAll;
  final ValueChanged<OpenForumTopic> onSwitchTopic;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key('open_forum_room_${topic.value}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(245),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: topic.color.withAlpha(170)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: onBackToAll,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.arrow_back_rounded,
                        size: 16,
                        color: SecretChatPalette.text,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'All topics',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: SecretChatPalette.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '$postCount ${postCount == 1 ? 'post' : 'posts'}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: SecretChatPalette.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: topic.color.withAlpha(80),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(topic.icon, color: SecretChatPalette.text, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Open Forum · ${topic.label}',
                      style: const TextStyle(
                        color: SecretChatPalette.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      topic.description,
                      style: const TextStyle(
                        color: SecretChatPalette.muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in OpenForumTopic.values) ...[
                  ChoiceChip(
                    label: Text(item.label),
                    selected: item == topic,
                    selectedColor: item.color.withAlpha(110),
                    onSelected: (_) => onSwitchTopic(item),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivacyNotice extends StatelessWidget {
  const _PrivacyNotice();

  @override
  Widget build(BuildContext context) {
    return const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.lock_rounded, size: 16, color: SecretChatPalette.muted),
        SizedBox(width: 6),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Safe Space - ',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                TextSpan(
                  text:
                      'Share anonymously in a moderated Forum for mental health and wellbeing.',
                ),
              ],
            ),
            style: TextStyle(
              color: SecretChatPalette.text,
              fontSize: 13,
              height: 1.25,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _FeedMessage extends StatelessWidget {
  const _FeedMessage({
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
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/secret_chat_model.dart';
import '../../../providers/insights_provider.dart';
import '../../../providers/report_provider.dart';
import '../../../providers/secret_chat_provider.dart';
import '../../../providers/user_provider.dart';
import '../../../routes/route_names.dart';
import '../screens/secret_chat_screen.dart';
import '../screens/secret_chat_thread_screen.dart';

class SecretChatPage extends StatefulWidget {
  const SecretChatPage({super.key});

  @override
  State<SecretChatPage> createState() => _SecretChatPageState();
}

class _SecretChatPageState extends State<SecretChatPage>
    with WidgetsBindingObserver {
  bool _handledRouteArgs = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<SecretChatProvider>();
      unawaited(provider.loadPosts());
      unawaited(provider.loadProfile(includeActivity: false));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_handledRouteArgs) return;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      _handledRouteArgs = true;
      final postId = args['postId']?.toString().trim() ?? '';
      final forumTopic = OpenForumTopic.fromValue(
        args['forumTopic']?.toString(),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final provider = context.read<SecretChatProvider>();
        if (forumTopic != null) {
          provider.selectOpenForumTopic(forumTopic);
        }
        if (postId.isNotEmpty) {
          final post = await provider.fetchPostById(postId);
          if (!mounted || post == null) return;
          final categoryColor = provider.categories
              .firstWhere(
                (c) => c.label == post.primaryCategory,
                orElse: () => provider.categories.first,
              )
              .color;
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SecretChatThreadScreen(
                post: post,
                categoryColor: categoryColor,
                fetchComments: provider.fetchComments,
                addComment: _addComment,
                onToggleLike: _toggleLike,
                onToggleSave: _toggleSave,
                onDeletePost: provider.deletePost,
                onDeleteComment: provider.deleteComment,
                onReport: provider.reportContent,
                postUpdates: provider,
                lookupPost: provider.postById,
                onCheckText: provider.checkText,
              ),
            ),
          );
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      // Silently refresh so posts restored by staff reflect immediately.
      unawaited(context.read<SecretChatProvider>().loadPosts(silent: true));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SecretChatProvider>();
    final topicCounts = <OpenForumTopic, int>{
      for (final topic in OpenForumTopic.values)
        topic: provider.openForumPostCount(topic),
    };

    return SecretChatScreen(
      posts: provider.visiblePosts,
      categories: provider.categories,
      selectedFilter: provider.selectedFilter,
      selectedSpace: provider.selectedSpace,
      selectedOpenForumTopic: provider.selectedOpenForumTopic,
      openForumTopicCounts: topicCounts,
      savedCount: provider.savedCount,
      searchQuery: provider.searchQuery,
      isLoading: provider.isLoading,
      errorMessage: provider.errorMessage,
      canCreate: provider.canCreate,
      profileAlias: provider.profile?.alias ?? 'Anonymous',
      profilePhotoUrl: provider.profile?.photoUrl,
      onFilterChanged: provider.setFilter,
      onSpaceChanged: provider.setSpace,
      onSelectOpenForumTopic: provider.selectOpenForumTopic,
      onSearchChanged: provider.setSearchQuery,
      onCreatePost: _createPost,
      onToggleLike: (postId) => _toggleLike(postId),
      onToggleSave: (postId) => _toggleSave(postId),
      onFetchComments: provider.fetchComments,
      onAddComment: _addComment,
      onRetry: provider.loadPosts,
      onRefresh: () => provider.loadPosts(silent: true),
      onProfile: _openForumProfile,
      onPostOpened: provider.recordUniqueRead,
      onRetryPost: provider.retryPost,
      onDeletePost: provider.deletePost,
      onDeleteComment: provider.deleteComment,
      onReport: provider.reportContent,
      postUpdates: provider,
      lookupPost: provider.postById,
      onCheckText: provider.checkText,
    );
  }

  Future<void> _openForumProfile() async {
    await Navigator.pushNamed(context, RouteNames.secretChatProfile);
    if (!mounted) return;
    await context.read<SecretChatProvider>().loadProfile(
      includeActivity: false,
    );
  }

  Future<void> _createPost({
    required String message,
    required List<String> categories,
    ForumSpace forumSpace = ForumSpace.general,
    OpenForumTopic? openForumTopic,
  }) async {
    await context.read<SecretChatProvider>().createPost(
      message: message,
      categories: categories,
      forumSpace: forumSpace,
      openForumTopic: openForumTopic,
    );
    _refreshProfileAndReport();
  }

  Future<SecretChatComment?> _addComment({
    required String postId,
    required String message,
  }) async {
    final saved = await context.read<SecretChatProvider>().addComment(
      postId: postId,
      message: message,
    );
    _refreshProfileAndReport();
    return saved;
  }

  Future<void> _toggleLike(String postId) async {
    await context.read<SecretChatProvider>().toggleLike(postId);
    _refreshProfileAndReport();
  }

  Future<void> _toggleSave(String postId) async {
    await context.read<SecretChatProvider>().toggleSave(postId);
    _refreshProfileAndReport();
  }

  Future<void> _refreshProfileAndReport() async {
    final userProvider = _readProviderOrNull<UserProvider>();
    final userId = userProvider?.user?.id;
    if (userId == null || userId.trim().isEmpty) return;

    try {
      await userProvider?.loadProfile(userId);
      await _readProviderOrNull<ReportProvider>()?.refreshWeeklyReport(userId);
      if (!mounted) return;
      await _readProviderOrNull<InsightsProvider>()?.refreshLoadedContext(
        userId,
      );
    } catch (_) {
      // Forum changes remain saved even if the summary refresh is delayed.
    }
  }

  T? _readProviderOrNull<T>() {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }
}

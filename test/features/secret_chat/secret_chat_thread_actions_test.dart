import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/secret_chat/screens/secret_chat_screen.dart';
import 'package:mind_mates/features/secret_chat/screens/secret_chat_thread_screen.dart';
import 'package:mind_mates/features/secret_chat/widgets/secret_chat_post_card.dart';
import 'package:mind_mates/models/secret_chat_model.dart';

void main() {
  testWidgets('tapping reply inside the thread focuses the reply box', (
    tester,
  ) async {
    await tester.pumpWidget(_thread());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.mode_comment_outlined));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.focusNode!.hasFocus, isTrue);
  });

  testWidgets('the thread shows the latest counts from the feed', (
    tester,
  ) async {
    final updates = ValueNotifier(0);
    var current = _post(likeCount: 1);
    await tester.pumpWidget(
      _thread(postUpdates: updates, lookupPost: (_) => current),
    );
    await tester.pumpAndSettle();
    expect(find.text('1'), findsWidgets);

    current = _post(likeCount: 7);
    updates.value++;
    await tester.pump();

    expect(find.text('7'), findsOneWidget);
  });

  testWidgets('others see Report on a post; the report is sent', (
    tester,
  ) async {
    final reports = <String>[];
    await tester.pumpWidget(
      _feed(
        onReport:
            ({
              required target,
              required targetId,
              required reason,
              details = '',
            }) async {
              reports.add('${target.value}:$targetId:${reason.value}');
            },
      ),
    );
    await _settle(tester);

    await tester.tap(find.byTooltip('Post options'));
    await _settle(tester);
    expect(find.text('Delete post'), findsNothing);
    await tester.tap(find.text('Report post'));
    await _settle(tester);

    await tester.tap(find.text('Spam or off-topic'));
    await tester.pump();
    await tester.tap(find.text('Send report'));
    await _settle(tester);

    expect(reports, ['post:post_1:spam']);
    expect(find.textContaining('Report submitted'), findsOneWidget);
  });

  testWidgets('report sheet shows loading indicator while sending and preserves draft on error', (
    tester,
  ) async {
    final gate = Completer<void>();
    await tester.pumpWidget(
      _feed(
        onReport:
            ({
              required target,
              required targetId,
              required reason,
              details = '',
            }) => gate.future,
      ),
    );
    await _settle(tester);

    await tester.tap(find.byTooltip('Post options'));
    await _settle(tester);
    await tester.tap(find.text('Report post'));
    await _settle(tester);

    await tester.tap(find.text('Spam or off-topic'));
    await tester.pump();
    await tester.tap(find.text('Send report'));
    await tester.pump();

    expect(find.byKey(const Key('forum_report_loading_bar')), findsOneWidget);
    expect(find.text('Sending report...'), findsOneWidget);

    gate.completeError('Network temporarily unavailable');
    await _settle(tester);
    expect(find.text('Network temporarily unavailable'), findsOneWidget);
    expect(find.text('Send report'), findsOneWidget);
  });

  testWidgets('Send report stays disabled until a reason is chosen', (
    tester,
  ) async {
    await tester.pumpWidget(
      _feed(
        onReport:
            ({
              required target,
              required targetId,
              required reason,
              details = '',
            }) async {},
      ),
    );
    await _settle(tester);
    await tester.tap(find.byTooltip('Post options'));
    await _settle(tester);
    await tester.tap(find.text('Report post'));
    await _settle(tester);

    final send = tester.widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text('Send report'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    );
    expect(send.onPressed, isNull);
  });

  testWidgets('your own reply can be deleted; others can be reported', (
    tester,
  ) async {
    final deleted = <String>[];
    await tester.pumpWidget(
      _thread(
        comments: [
          _comment('mine', isMine: true),
          _comment('theirs', isMine: false),
        ],
        onDeleteComment: (comment) async => deleted.add(comment.id),
      ),
    );
    await tester.pumpAndSettle();

    final menus = find.byTooltip('Reply options');
    expect(menus, findsNWidgets(2));

    await tester.tap(menus.last);
    await tester.pumpAndSettle();
    expect(find.text('Report reply'), findsOneWidget);
    expect(find.text('Delete reply'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    await tester.tap(menus.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete reply'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(deleted, ['mine']);
    expect(find.text('Reply from mine'), findsNothing);
    expect(find.text('Reply from theirs'), findsOneWidget);
  });

  test('time ago reads like a thread', () {
    final now = DateTime(2026, 11, 29, 12);
    expect(secretChatTimeAgo(now, now: now), 'now');
    expect(
      secretChatTimeAgo(now.subtract(const Duration(minutes: 5)), now: now),
      '5m',
    );
    expect(
      secretChatTimeAgo(now.subtract(const Duration(hours: 3)), now: now),
      '3h',
    );
    expect(
      secretChatTimeAgo(now.subtract(const Duration(days: 2)), now: now),
      '2d',
    );
    expect(secretChatTimeAgo(DateTime(2026, 11, 3), now: now), 'Nov 3');
  });
}

/// The feed's background animates forever, so pump a fixed time instead.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

SecretChatModel _post({int likeCount = 1}) => SecretChatModel(
  id: 'post_1',
  message: 'Exams are a lot this week.',
  createdAt: DateTime(2026, 11, 28),
  category: 'Stress',
  likeCount: likeCount,
  commentCount: 2,
  authorId: 'someone_else',
);

SecretChatComment _comment(String id, {required bool isMine}) =>
    SecretChatComment(
      id: id,
      postId: 'post_1',
      message: 'Reply from $id',
      createdAt: DateTime(2026, 11, 28),
      authorId: isMine ? 'me' : 'other',
      isMine: isMine,
    );

Widget _thread({
  List<SecretChatComment>? comments,
  Future<void> Function(SecretChatComment comment)? onDeleteComment,
  Listenable? postUpdates,
  SecretChatModel? Function(String postId)? lookupPost,
}) {
  return MaterialApp(
    home: SecretChatThreadScreen(
      post: _post(),
      categoryColor: Colors.orange,
      fetchComments: (_) async => comments ?? const [],
      addComment: ({required postId, required message}) async => null,
      onToggleLike: (_) {},
      onToggleSave: (_) {},
      onDeleteComment: onDeleteComment,
      onReport:
          ({
            required target,
            required targetId,
            required reason,
            details = '',
          }) async {},
      postUpdates: postUpdates,
      lookupPost: lookupPost,
    ),
  );
}

Widget _feed({required ReportSecretChatContentForTest onReport}) {
  return MaterialApp(
    home: SecretChatScreen(
      posts: [_post()],
      categories: const [
        SecretChatCategory(label: 'Stress', color: Colors.orange),
      ],
      selectedFilter: SecretChatFilter.popular,
      savedCount: 0,
      searchQuery: '',
      isLoading: false,
      errorMessage: null,
      canCreate: true,
      onFilterChanged: (_) {},
      onSearchChanged: (_) {},
      onCreatePost:
          ({
            required message,
            required categories,
            forumSpace = ForumSpace.general,
            openForumTopic,
          }) async {},
      onToggleLike: (_) {},
      onToggleSave: (_) {},
      onFetchComments: (_) async => const [],
      onAddComment: ({required postId, required message}) async => null,
      onRetry: () {},
      onReport: onReport,
    ),
  );
}

typedef ReportSecretChatContentForTest =
    Future<void> Function({
      required SecretChatReportTarget target,
      required String targetId,
      required SecretChatReportReason reason,
      String details,
    });

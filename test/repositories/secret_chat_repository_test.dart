import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/repositories/secret_chat_repository.dart';
import 'package:mind_mates/services/firebase/firestore_service.dart';

void main() {
  test(
    'recent posts query is owner-scoped, active, newest-first, and limited',
    () async {
      final firestore = _CapturingFirestoreService();
      final repository = _TestSecretChatRepository(firestore);

      final posts = await repository.fetchRecentPosts();

      expect(posts, isEmpty);
      expect(firestore.collection, 'secret_chats');
      expect(firestore.whereEquals, {
        'authorId': 'user_1',
        'moderationStatus': 'active',
      });
      expect(firestore.orderBy, 'createdAt');
      expect(firestore.descending, isTrue);
      expect(firestore.limit, 3);
    },
  );

  test(
    'restored reports are ignored so restored posts reappear in the app feed',
    () async {
      final firestore = _CapturingFirestoreService(
        byCollection: {
          'secret_chat_reports': [
            {
              'id': 'post_still_hidden_user_1',
              'targetType': 'post',
              'targetId': 'still_hidden',
              'reporterId': 'user_1',
              'createdAt': DateTime(2026, 11, 29, 10),
            },
            {
              'id': 'post_restored_post_user_1',
              'targetType': 'post',
              'targetId': 'restored_post',
              'reporterId': 'user_1',
              'moderationOutcome': 'restored',
              'restoredAt': DateTime(2026, 11, 29, 11),
              'createdAt': DateTime(2026, 11, 29, 10),
            },
            {
              'id': 'post_legacy_restored_user_1',
              'targetType': 'post',
              'targetId': 'legacy_restored',
              'reporterId': 'user_1',
              'createdAt': DateTime(2026, 11, 29, 10),
            },
          ],
          'secret_chats': [
            {
              'id': 'still_hidden',
              'message': 'Still hidden by reporter',
              'category': 'Stress',
              'moderationStatus': 'active',
              'createdAt': DateTime(2026, 11, 29, 9),
            },
            {
              'id': 'restored_post',
              'message': 'Restored by moderator',
              'category': 'Stress',
              'moderationStatus': 'active',
              'restoredAt': DateTime(2026, 11, 29, 11),
              'createdAt': DateTime(2026, 11, 29, 9),
            },
            {
              'id': 'legacy_restored',
              'message': 'Restored post timestamp beats older report',
              'category': 'Support',
              'moderationStatus': 'active',
              'restoredAt': DateTime(2026, 11, 29, 12),
              'createdAt': DateTime(2026, 11, 29, 9),
            },
          ],
          'secret_chat_interactions': const [],
        },
      );
      final repository = _TestSecretChatRepository(firestore);

      final activeReports = await repository.fetchMyActiveReports();
      expect(activeReports.keys, contains('post_still_hidden'));
      expect(activeReports.keys, isNot(contains('post_restored_post')));

      final posts = await repository.fetchPosts();
      expect(posts.map((p) => p.id), ['restored_post', 'legacy_restored']);
    },
  );
}

class _TestSecretChatRepository extends SecretChatRepository {
  _TestSecretChatRepository(FirestoreService firestoreService)
    : super(firestoreService: firestoreService);

  @override
  String? get currentUserId => 'user_1';
}

class _CapturingFirestoreService extends FirestoreService {
  _CapturingFirestoreService({this.byCollection = const {}});

  final Map<String, List<Map<String, dynamic>>> byCollection;
  String? collection;
  Map<String, Object?>? whereEquals;
  String? orderBy;
  bool? descending;
  int? limit;

  @override
  Future<List<Map<String, dynamic>>> getDocuments(
    String collection, {
    Map<String, Object?> whereEquals = const {},
    String? orderBy,
    bool descending = true,
    int? limit,
  }) async {
    this.collection = collection;
    this.whereEquals = whereEquals;
    this.orderBy = orderBy;
    this.descending = descending;
    this.limit = limit;
    return byCollection[collection] ?? const [];
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../../../services/firebase/firebase_callable_router.dart';
import '../data/guidance_quick_replies.dart';
import '../widgets/counselor_unread_badges.dart';

class CounselorMessage {
  const CounselorMessage({
    required this.id,
    required this.text,
    required this.senderId,
    this.createdAt,
    this.pendingWrites = false,
    this.acknowledged = false,
  });
  final String id;
  final String text;
  final String senderId;
  final DateTime? createdAt;
  final bool pendingWrites;
  final bool acknowledged;
}

/// The text is not one of the approved quick replies and was never written.
class QuickReplyNotAllowedException implements Exception {
  const QuickReplyNotAllowedException();
  @override
  String toString() => 'QuickReplyNotAllowedException';
}

/// The latest moment a counselor is known to have seen this thread: an
/// explicit read stamp, or a counselor reply (which implies the earlier
/// messages were read). Own messages at or before it show Seen.
DateTime? counselorSeenThrough(Map<String, dynamic> thread) {
  DateTime? latest;
  for (final key in const ['counselorReadAt', 'lastCounselorMessageAt']) {
    final value = thread[key];
    if (value is Timestamp &&
        (latest == null || value.toDate().isAfter(latest))) {
      latest = value.toDate();
    }
  }
  return latest;
}

abstract class CounselorChatRepository {
  Stream<List<CounselorMessage>> watch(String uid);

  /// When a counselor last opened this thread, or null if never (or unknown).
  Stream<DateTime?> watchCounselorReadAt(String uid) => Stream.value(null);
  String newMessageId(String uid);
  Future<void> send(String uid, String id, String text);
  Future<void> markRepliesRead(String uid);
}

bool _isEmployeeProfile(Map<String, dynamic> data) {
  for (final raw in [
    data['populationRole'],
    data['declaredRole'],
    data['role'],
  ]) {
    if (raw is! String) continue;
    final normalized = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\s_-]+'), '');
    if (normalized.isEmpty) continue;
    if (normalized == 'student') return false;
    if (normalized == 'teaching' ||
        normalized == 'faculty' ||
        normalized == 'teachingpersonnel' ||
        normalized == 'nonteaching' ||
        normalized == 'staff' ||
        normalized == 'nonteachingpersonnel') {
      return true;
    }
  }
  return false;
}

class FirestoreCounselorChatRepository implements CounselorChatRepository {
  FirestoreCounselorChatRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance;
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  @override
  Stream<List<CounselorMessage>> watch(String uid) => _db
      .collection('counselor_threads')
      .doc(uid)
      .collection('messages')
      .orderBy('createdAt')
      .snapshots(includeMetadataChanges: true)
      .map((snapshot) {
        final messages = snapshot.docs.map((doc) {
          final data = doc.data();
          final timestamp = data['createdAt'];
          return CounselorMessage(
            id: doc.id,
            text: data['text'] is String ? data['text'] as String : '',
            senderId: data['senderId'] is String
                ? data['senderId'] as String
                : '',
            createdAt: timestamp is Timestamp ? timestamp.toDate() : null,
            pendingWrites: doc.metadata.hasPendingWrites,
          );
        }).toList();
        messages.sort((a, b) {
          if (a.createdAt == null) {
            return b.createdAt == null ? a.id.compareTo(b.id) : 1;
          }
          if (b.createdAt == null) return -1;
          final order = a.createdAt!.compareTo(b.createdAt!);
          return order == 0 ? a.id.compareTo(b.id) : order;
        });
        return messages;
      });

  @override
  Stream<DateTime?> watchCounselorReadAt(String uid) => _db
      .collection('counselor_threads')
      .doc(uid)
      .snapshots()
      .map((snapshot) => counselorSeenThrough(snapshot.data() ?? {}));

  @override
  String newMessageId(String uid) => _db
      .collection('counselor_threads')
      .doc(uid)
      .collection('messages')
      .doc()
      .id;

  @override
  Future<void> send(String uid, String id, String text) async {
    if (_auth.currentUser?.uid != uid) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unauthenticated',
      );
    }
    if (text.trim().isEmpty || text.length > 1600) {
      throw ArgumentError('Invalid message');
    }
    final db = _db;
    final thread = db.collection('counselor_threads').doc(uid);
    final message = thread.collection('messages').doc(id);
    // Transactions fail offline instead of claiming queued writes are Sent.
    // An ambiguous acknowledgment is safe to retry using the same ID.
    await db.runTransaction((transaction) async {
      final existing = await transaction.get(message);
      if (existing.exists) {
        final data = existing.data()!;
        if (data['senderId'] != uid ||
            data['senderRole'] != 'user' ||
            data['text'] != text) {
          throw StateError('Message ID conflict');
        }
        return;
      }
      // Checked after the ID lookup so an already delivered legacy message
      // reconciles, while an undelivered one is never written.
      if (!isGuidanceAllowedText(text)) {
        throw const QuickReplyNotAllowedException();
      }
      final profile = await db.collection('users').doc(uid).get();
      final initialProfileData = profile.data() ?? <String, dynamic>{};
      final isEmployee = _isEmployeeProfile(initialProfileData);
      String collegeId =
          (initialProfileData['collegeId'] as String?)?.trim() ?? '';

      if (collegeId.isEmpty && !isEmployee) {
        await FirebaseFunctions.instance
            .routedCallable('repairMyStudentCollege')
            .call<void>();

        final refreshedProfile = await db
            .collection('users')
            .doc(uid)
            .get(const GetOptions(source: Source.server));

        collegeId =
            (refreshedProfile.data()?['collegeId'] as String?)?.trim() ?? '';

        if (collegeId.isEmpty) {
          throw StateError(
            'College assignment could not be verified. Contact PACC.',
          );
        }
      }
      // Store only the registered display name in the counselor-visible thread;
      // never expose the full private users/{uid} document to counselors.
      final verifiedProfile = await db.collection('users').doc(uid).get();
      final profileData = verifiedProfile.data() ?? <String, dynamic>{};
      final registeredName = (profileData['name'] as String?) ?? '';
      final first = (profileData['firstName'] as String?)?.trim() ?? '';
      final middle = (profileData['middleName'] as String?)?.trim() ?? '';
      final last = (profileData['lastName'] as String?)?.trim() ?? '';
      final parts = [first, middle, last].where((v) => v.isNotEmpty).toList();
      final studentName = first.isNotEmpty && last.isNotEmpty
          ? parts.join(' ')
          : registeredName;
      transaction.set(thread, {
        'userId': uid,
        'collegeId': collegeId,
        'updatedAt': FieldValue.serverTimestamp(),
        'lastStudentMessageAt': FieldValue.serverTimestamp(),
        'lastStudentMessageId': message.id,
        if (studentName.isNotEmpty) 'studentName': studentName,
      }, SetOptions(merge: true));
      transaction.set(message, {
        'senderId': uid,
        'senderRole': 'user',
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<void> markRepliesRead(String uid) async {
    if (_auth.currentUser?.uid != uid) return;
    final thread = _db.collection('counselor_threads').doc(uid);
    final snapshot = await thread.get();
    final data = snapshot.data() ?? {};
    if (studentThreadUnread(data)) {
      // The counselor message actually seen, so a later reply is never Read.
      try {
        // The counselor message actually seen, so a later reply is never Seen.
        await thread.update({'studentReadAt': data['lastCounselorMessageAt']});
      } on FirebaseException catch (error) {
        // Rules from before quick replies accept only the write time.
        if (error.code != 'permission-denied') rethrow;
        await thread.update({'studentReadAt': FieldValue.serverTimestamp()});
      }
    }
  }
}

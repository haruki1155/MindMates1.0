// SDK document types are intentionally doubled here without adding mocking dependencies.
// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/counseling/data/guidance_quick_replies.dart';
import 'package:mind_mates/features/counseling/repositories/counselor_chat_repository.dart';

// Small SDK doubles exercise the actual repository transaction and schema.
class TestAuth extends Fake implements FirebaseAuth {
  String? signedIn = 'student';
  @override
  User? get currentUser => signedIn == null ? null : TestUser(signedIn!);
}

class TestUser extends Fake implements User {
  TestUser(this.uid);
  @override
  final String uid;
}

class TestSnapshot extends Fake
    implements DocumentSnapshot<Map<String, dynamic>> {
  TestSnapshot(this.value);
  final Map<String, dynamic>? value;
  @override
  bool get exists => value != null;
  @override
  Map<String, dynamic>? data() => value;
}

class TestReference extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  TestReference(this.db, this.path);
  final TestFirestore db;
  @override
  final String path;
  @override
  String get id => path.split('/').last;
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      TestCollection(db, '${this.path}/$path');
  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async => TestSnapshot(db.documents[path]);
  @override
  Future<void> update(Map<Object, Object?> data) async {
    final error = db.updateErrors.remove(path);
    if (error != null) throw error;
    db.updates.add(data.map((k, v) => MapEntry(k.toString(), v)));
    db.documents[path] = {
      ...?db.documents[path],
      ...data.map((k, v) => MapEntry(k.toString(), v)),
    };
  }
}

class TestCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  TestCollection(this.db, this.path);
  final TestFirestore db;
  @override
  final String path;
  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      TestReference(db, '${this.path}/${path ?? 'generated'}');
}

class TestTransaction extends Fake implements Transaction {
  TestTransaction(this.db);
  final TestFirestore db;
  final writes = <String, Map<String, dynamic>>{};
  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> documentReference,
  ) async =>
      TestSnapshot(db.documents[documentReference.path]) as DocumentSnapshot<T>;
  @override
  Transaction set<T>(
    DocumentReference<T> documentReference,
    T data, [
    SetOptions? options,
  ]) {
    writes[documentReference.path] = {
      ...?db.documents[documentReference.path],
      ...data as Map<String, dynamic>,
    };
    return this;
  }
}

class TestFirestore extends Fake implements FirebaseFirestore {
  final documents = <String, Map<String, dynamic>>{
    'users/student': {'collegeId': 'college-1', 'name': 'Student Name'},
  };
  int committedMessages = 0;
  bool loseAcknowledgment = false;
  final updateErrors = <String, Object>{};
  final updates = <Map<String, Object?>>[];
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      TestCollection(this, path);
  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    final transaction = TestTransaction(this);
    final result = await transactionHandler(transaction);
    committedMessages += transaction.writes.keys
        .where((path) => path.contains('/messages/'))
        .length;
    documents.addAll(transaction.writes);
    if (loseAcknowledgment) {
      loseAcknowledgment = false;
      throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    }
    return result;
  }
}

void main() {
  test(
    'lost acknowledgment retries the same document without duplicate message or badge writes',
    () async {
      final db = TestFirestore()..loseAcknowledgment = true;
      final repo = FirestoreCounselorChatRepository(
        firestore: db,
        auth: TestAuth(),
      );
      await expectLater(
        repo.send('student', 'stable-id', 'Noted.'),
        throwsA(isA<FirebaseException>()),
      );
      final thread = Map<String, dynamic>.from(
        db.documents['counselor_threads/student']!,
      );
      await repo.send('student', 'stable-id', 'Noted.');
      expect(db.committedMessages, 1);
      expect(db.documents['counselor_threads/student'], thread);
      expect(thread['collegeId'], 'college-1');
      expect(thread['lastStudentMessageId'], 'stable-id');
      expect(
        db.documents['counselor_threads/student/messages/stable-id']!.keys,
        unorderedEquals(['senderId', 'senderRole', 'text', 'createdAt']),
      );
    },
  );
  test(
    'rejects changed payload for an existing ID and unauthenticated writes',
    () async {
      final db = TestFirestore();
      final auth = TestAuth();
      final repo = FirestoreCounselorChatRepository(firestore: db, auth: auth);
      await repo.send('student', 'id', 'Noted.');
      await expectLater(
        repo.send('student', 'id', 'I understand.'),
        throwsStateError,
      );
      auth.signedIn = null;
      await expectLater(
        repo.send('student', 'other-id', 'Noted.'),
        throwsA(isA<FirebaseException>()),
      );
      expect(db.committedMessages, 1);
    },
  );

  test('send rejects free text before any write', () async {
    final db = TestFirestore();
    final repo = FirestoreCounselorChatRepository(
      firestore: db,
      auth: TestAuth(),
    );
    await expectLater(
      repo.send('student', 'm1', 'Hello counselor'),
      throwsA(isA<QuickReplyNotAllowedException>()),
    );
    expect(db.committedMessages, 0);
    expect(db.documents.containsKey('counselor_threads/student'), isFalse);
  });

  test('send writes each approved reply with its canonical text', () async {
    final db = TestFirestore();
    final repo = FirestoreCounselorChatRepository(
      firestore: db,
      auth: TestAuth(),
    );
    for (final (index, reply) in guidanceQuickReplies.indexed) {
      await repo.send('student', 'm$index', reply.text);
      expect(
        db.documents['counselor_threads/student/messages/m$index']!['text'],
        reply.text,
      );
    }
    expect(db.committedMessages, guidanceQuickReplies.length);
  });

  test('a delivered legacy message reconciles without a new write', () async {
    final db = TestFirestore();
    db.documents['counselor_threads/student/messages/legacy-1'] = {
      'senderId': 'student',
      'senderRole': 'user',
      'text': 'An old free-text message',
    };
    final repo = FirestoreCounselorChatRepository(
      firestore: db,
      auth: TestAuth(),
    );
    await repo.send('student', 'legacy-1', 'An old free-text message');
    expect(db.committedMessages, 0);
  });

  test('a retried approved reply with the same ID is idempotent', () async {
    final db = TestFirestore();
    final repo = FirestoreCounselorChatRepository(
      firestore: db,
      auth: TestAuth(),
    );
    await repo.send('student', 'same', 'I am available.');
    await repo.send('student', 'same', 'I am available.');
    expect(db.committedMessages, 1);
  });

  test(
    'markRepliesRead records the counselor message the student saw',
    () async {
      final db = TestFirestore();
      final seen = Timestamp.fromDate(DateTime.utc(2026, 11, 22, 10));
      db.documents['counselor_threads/student'] = {
        'userId': 'student',
        'lastCounselorMessageAt': seen,
      };
      final repo = FirestoreCounselorChatRepository(
        firestore: db,
        auth: TestAuth(),
      );
      await repo.markRepliesRead('student');
      expect(db.documents['counselor_threads/student']!['studentReadAt'], seen);
    },
  );

  test(
    'older rules refuse the seen time, so the read time falls back to now',
    () async {
      final db = TestFirestore();
      final seen = Timestamp.fromDate(DateTime.utc(2026, 11, 22, 10));
      db.documents['counselor_threads/student'] = {
        'userId': 'student',
        'lastCounselorMessageAt': seen,
      };
      db.updateErrors['counselor_threads/student'] = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
      final repo = FirestoreCounselorChatRepository(
        firestore: db,
        auth: TestAuth(),
      );
      await repo.markRepliesRead('student');
      expect(db.updates, hasLength(1));
      expect(db.updates.single['studentReadAt'], isA<FieldValue>());
    },
  );

  test('a counselor reply after a message also counts as seen', () {
    final read = Timestamp.fromDate(DateTime.utc(2026, 11, 22, 9));
    final reply = Timestamp.fromDate(DateTime.utc(2026, 11, 22, 10));
    expect(counselorSeenThrough({}), isNull);
    expect(counselorSeenThrough({'counselorReadAt': read}), read.toDate());
    expect(
      counselorSeenThrough({
        'counselorReadAt': read,
        'lastCounselorMessageAt': reply,
      }),
      reply.toDate(),
    );
    expect(
      counselorSeenThrough({'lastCounselorMessageAt': reply}),
      reply.toDate(),
    );
  });

  test(
    'non-teaching and teaching employees without collegeId send without triggering student college repair',
    () async {
      final db = TestFirestore();
      db.documents['users/non-teaching-1'] = {
        'populationRole': 'nonTeaching',
        'name': 'Elena Cruz',
      };
      db.documents['users/teaching-1'] = {
        'populationRole': 'teaching',
        'collegeId': '',
        'name': 'Jose Rizal',
      };
      db.documents['users/teaching-college'] = {
        'populationRole': 'teaching',
        'collegeId': 'college-cite',
        'name': 'Maria Santos',
      };
      final auth = TestAuth();
      final repo = FirestoreCounselorChatRepository(firestore: db, auth: auth);

      auth.signedIn = 'non-teaching-1';
      await repo.send('non-teaching-1', 'm1', 'I need clarification.');
      expect(
        db.documents['counselor_threads/non-teaching-1']!['collegeId'],
        '',
      );
      expect(
        db.documents['counselor_threads/non-teaching-1']!['studentName'],
        'Elena Cruz',
      );

      auth.signedIn = 'teaching-1';
      await repo.send('teaching-1', 'm2', 'Noted.');
      expect(db.documents['counselor_threads/teaching-1']!['collegeId'], '');

      auth.signedIn = 'teaching-college';
      await repo.send('teaching-college', 'm3', 'Noted.');
      expect(
        db.documents['counselor_threads/teaching-college']!['collegeId'],
        'college-cite',
      );
      expect(db.committedMessages, 3);
    },
  );
}

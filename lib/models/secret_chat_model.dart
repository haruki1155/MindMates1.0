import 'package:flutter/material.dart';

import '../core/utils/firestore_mapper.dart';

enum SecretChatFilter { popular, mine, saved }

enum ForumSpace {
  general('general', 'Forum'),
  openForum('open_forum', 'Open Forum');

  const ForumSpace(this.value, this.label);

  final String value;
  final String label;
}

/// Curated topic rooms inside Open Forum (strictly capped at 3 categories).
/// Wire values must match `OPEN_FORUM_TOPICS` in `functions/src/secret_chat_publish.ts`.
enum OpenForumTopic {
  academicStress(
    'academic_stress',
    'Academic & Stress',
    'Exams, deadlines, coursework, and study burnout',
    'School Pressure',
    Color(0xFFFF9D76),
    Icons.school_outlined,
  ),
  mentalWellness(
    'mental_wellness',
    'Mental Wellness & Coping',
    'Anxiety, emotions, grounding, and daily self-care',
    'Mental Health',
    Color(0xFF71D6A4),
    Icons.spa_outlined,
  ),
  peerSupport(
    'peer_support',
    'Peer Support & Positivity',
    'Encouragement, gratitude, wins, and checking in',
    'Support',
    Color(0xFF76A9FF),
    Icons.volunteer_activism_outlined,
  );

  const OpenForumTopic(
    this.value,
    this.label,
    this.description,
    this.defaultCategory,
    this.color,
    this.icon,
  );

  final String value;
  final String label;
  final String description;
  final String defaultCategory;
  final Color color;
  final IconData icon;

  static OpenForumTopic? fromValue(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    for (final topic in OpenForumTopic.values) {
      if (topic.value == trimmed) return topic;
    }
    return null;
  }
}

class SecretChatModel {
  const SecretChatModel({
    required this.id,
    required this.message,
    required this.createdAt,
    required this.category,
    this.categories = const [],
    this.forumSpace = 'general',
    this.openForumTopic,
    this.restoredAt,
    required this.likeCount,
    required this.commentCount,
    this.readCount = 0,
    this.authorId,
    this.authorAlias = 'Anonymous',
    this.authorPhotoUrl,
    this.moderationStatus = 'active',
    this.safetyLabels = const [],
    this.isAnonymous = true,
    this.isLiked = false,
    this.isSaved = false,
    this.isMine = false,
    this.isPending = false,
    this.hasFailed = false,
  });

  final String id;
  final String message;
  final DateTime createdAt;
  final String category;
  final List<String> categories;
  final String forumSpace;
  final String? openForumTopic;
  final DateTime? restoredAt;
  final int likeCount;
  final int commentCount;
  final int readCount;
  final String? authorId;
  final String authorAlias;
  final String? authorPhotoUrl;
  final String moderationStatus;
  final List<String> safetyLabels;
  final bool isAnonymous;
  final bool isLiked;
  final bool isSaved;
  final bool isMine;
  final bool isPending;
  final bool hasFailed;

  List<String> get categoryList =>
      categories.isEmpty ? <String>[category] : categories;
  String get primaryCategory => categoryList.first;
  OpenForumTopic? get openForumTopicEnum =>
      OpenForumTopic.fromValue(openForumTopic);
  bool get isOpenForum =>
      forumSpace == ForumSpace.openForum.value && openForumTopicEnum != null;

  SecretChatModel copyWith({
    String? id,
    String? message,
    DateTime? createdAt,
    String? category,
    List<String>? categories,
    String? forumSpace,
    String? openForumTopic,
    DateTime? restoredAt,
    int? likeCount,
    int? commentCount,
    int? readCount,
    String? authorId,
    String? authorAlias,
    String? authorPhotoUrl,
    bool clearAuthorPhotoUrl = false,
    String? moderationStatus,
    List<String>? safetyLabels,
    bool? isAnonymous,
    bool? isLiked,
    bool? isSaved,
    bool? isMine,
    bool? isPending,
    bool? hasFailed,
  }) {
    return SecretChatModel(
      id: id ?? this.id,
      message: message ?? this.message,
      createdAt: createdAt ?? this.createdAt,
      category: category ?? this.category,
      categories: categories ?? this.categories,
      forumSpace: forumSpace ?? this.forumSpace,
      openForumTopic: openForumTopic ?? this.openForumTopic,
      restoredAt: restoredAt ?? this.restoredAt,
      likeCount: likeCount ?? this.likeCount,
      commentCount: commentCount ?? this.commentCount,
      readCount: readCount ?? this.readCount,
      authorId: authorId ?? this.authorId,
      authorAlias: authorAlias ?? this.authorAlias,
      authorPhotoUrl: clearAuthorPhotoUrl
          ? null
          : (authorPhotoUrl ?? this.authorPhotoUrl),
      moderationStatus: moderationStatus ?? this.moderationStatus,
      safetyLabels: safetyLabels ?? this.safetyLabels,
      isAnonymous: isAnonymous ?? this.isAnonymous,
      isLiked: isLiked ?? this.isLiked,
      isSaved: isSaved ?? this.isSaved,
      isMine: isMine ?? this.isMine,
      isPending: isPending ?? this.isPending,
      hasFailed: hasFailed ?? this.hasFailed,
    );
  }

  factory SecretChatModel.fromJson(
    Map<String, dynamic> json, {
    String? id,
    String? currentUserId,
    bool isLiked = false,
    bool isSaved = false,
  }) {
    final authorId = json['authorId']?.toString();
    final categories = _stringList(json['categories']);
    final legacyCategory = (json['category'] ?? 'Mental Health').toString();
    final rawSpace = _optionalString(json['forumSpace']);
    final rawTopic = _optionalString(json['openForumTopic']);
    return SecretChatModel(
      id: (json['id'] ?? id ?? '').toString(),
      message: (json['message'] ?? '').toString(),
      createdAt: dateTimeFromFirestoreOrNow(json['createdAt']),
      category: categories.isEmpty ? legacyCategory : categories.first,
      categories: categories.isEmpty ? <String>[legacyCategory] : categories,
      forumSpace: rawSpace == ForumSpace.openForum.value
          ? ForumSpace.openForum.value
          : ForumSpace.general.value,
      openForumTopic: rawTopic,
      restoredAt: dateTimeFromFirestore(json['restoredAt']),
      likeCount: intFromFirestore(json['likeCount']),
      commentCount: intFromFirestore(json['commentCount']),
      readCount: intFromFirestore(json['readCount']),
      authorId: authorId,
      authorAlias: (json['authorAlias'] ?? 'Anonymous').toString(),
      authorPhotoUrl: _optionalString(json['authorPhotoUrl']),
      moderationStatus: (json['moderationStatus'] ?? 'active').toString(),
      safetyLabels: _stringList(json['safetyLabels']),
      isAnonymous: boolFromFirestore(json['isAnonymous'], fallback: true),
      isLiked: isLiked,
      isSaved: isSaved,
      isMine: currentUserId != null && authorId == currentUserId,
    );
  }

  Map<String, dynamic> toJson({required String authorId}) {
    return {
      'authorId': authorId,
      'message': message,
      'category': category,
      'categories': categoryList,
      'forumSpace': forumSpace,
      if (openForumTopic != null) 'openForumTopic': openForumTopic,
      'createdAt': createdAt,
      'likeCount': likeCount,
      'commentCount': commentCount,
      'readCount': readCount,
      'moderationStatus': moderationStatus,
      'safetyLabels': safetyLabels,
      'isAnonymous': isAnonymous,
    };
  }
}

class SecretChatComment {
  const SecretChatComment({
    required this.id,
    required this.postId,
    required this.message,
    required this.createdAt,
    this.restoredAt,
    this.authorId,
    this.authorAlias = 'Anonymous',
    this.authorPhotoUrl,
    this.moderationStatus = 'active',
    this.safetyLabels = const [],
    this.isAnonymous = true,
    this.isMine = false,
    this.isPending = false,
    this.hasFailed = false,
  });

  final String id;
  final String postId;
  final String message;
  final DateTime createdAt;
  final DateTime? restoredAt;
  final String? authorId;
  final String authorAlias;
  final String? authorPhotoUrl;
  final String moderationStatus;
  final List<String> safetyLabels;
  final bool isAnonymous;
  final bool isMine;
  final bool isPending;
  final bool hasFailed;

  SecretChatComment copyWith({
    String? id,
    String? authorAlias,
    String? authorPhotoUrl,
    bool? isPending,
    bool? hasFailed,
  }) {
    return SecretChatComment(
      id: id ?? this.id,
      postId: postId,
      message: message,
      createdAt: createdAt,
      restoredAt: restoredAt,
      authorId: authorId,
      authorAlias: authorAlias ?? this.authorAlias,
      authorPhotoUrl: authorPhotoUrl ?? this.authorPhotoUrl,
      moderationStatus: moderationStatus,
      safetyLabels: safetyLabels,
      isAnonymous: isAnonymous,
      isMine: isMine,
      isPending: isPending ?? this.isPending,
      hasFailed: hasFailed ?? this.hasFailed,
    );
  }

  factory SecretChatComment.fromJson(
    Map<String, dynamic> json, {
    String? id,
    String? currentUserId,
  }) {
    final authorId = json['authorId']?.toString();
    return SecretChatComment(
      id: (json['id'] ?? id ?? '').toString(),
      postId: (json['postId'] ?? '').toString(),
      message: (json['message'] ?? '').toString(),
      createdAt: dateTimeFromFirestoreOrNow(json['createdAt']),
      restoredAt: dateTimeFromFirestore(json['restoredAt']),
      authorId: authorId,
      authorAlias: (json['authorAlias'] ?? 'Anonymous').toString(),
      authorPhotoUrl: _optionalString(json['authorPhotoUrl']),
      moderationStatus: (json['moderationStatus'] ?? 'active').toString(),
      safetyLabels: _stringList(json['safetyLabels']),
      isAnonymous: boolFromFirestore(json['isAnonymous'], fallback: true),
      isMine: currentUserId != null && authorId == currentUserId,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'postId': postId,
      'authorId': authorId,
      'message': message,
      'createdAt': createdAt,
      'moderationStatus': moderationStatus,
      'safetyLabels': safetyLabels,
      'isAnonymous': isAnonymous,
    };
  }
}

String? _optionalString(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

/// Reasons a student can give when reporting a post or reply. The wire values
/// must match `REPORT_REASONS` in `functions/src/secret_chat_reports.ts`.
enum SecretChatReportReason {
  bullying('bullying', 'Bullying or harassment'),
  selfHarmConcern('self_harm_concern', "I'm worried about someone's safety"),
  personalInfo('personal_info', 'Shares personal information'),
  spam('spam', 'Spam or off-topic'),
  other('other', 'Something else');

  const SecretChatReportReason(this.value, this.label);

  final String value;
  final String label;
}

enum SecretChatReportTarget {
  post('post'),
  comment('comment');

  const SecretChatReportTarget(this.value);

  final String value;
}

class SecretChatCategory {
  const SecretChatCategory({required this.label, required this.color});

  final String label;
  final Color color;
}

List<String> _stringList(Object? value) {
  if (value is! List) return const [];
  return value
      .map((item) => item.toString().trim())
      .where((item) => item.isNotEmpty)
      .toList(growable: false);
}

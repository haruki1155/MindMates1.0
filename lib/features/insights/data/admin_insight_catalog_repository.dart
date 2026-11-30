import 'package:firebase_auth/firebase_auth.dart';

import '../../../database/firestore_collections.dart';
import '../../../repositories/insights_seed_data.dart';
import '../../../services/firebase/firestore_service.dart';
import '../models/insights_models.dart';

abstract class AdminInsightCatalogDataSource {
  Future<List<Map<String, dynamic>>> loadAll();

  /// Merges [data] into `insight_content/{id}`.
  Future<void> merge(String id, Map<String, dynamic> data);

  /// Permanently deletes `insight_content/{id}`.
  Future<void> delete(String id);
}

class FirestoreAdminInsightCatalogDataSource
    implements AdminInsightCatalogDataSource {
  FirestoreAdminInsightCatalogDataSource([FirestoreService? service])
    : _service = service ?? FirestoreService();

  final FirestoreService _service;

  // Unordered on purpose: Firestore orderBy would drop docs lacking sortOrder.
  @override
  Future<List<Map<String, dynamic>>> loadAll() =>
      _service.getDocuments(FirestoreCollections.insightContent);

  @override
  Future<void> merge(String id, Map<String, dynamic> data) => _service
      .setDocument(FirestoreCollections.insightContent, id, data, merge: true);

  @override
  Future<void> delete(String id) =>
      _service.deleteDocument(FirestoreCollections.insightContent, id);
}

class InsightCatalogValidationException implements Exception {
  const InsightCatalogValidationException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Built-in institutional source metadata for internal MindMate guides that do
/// not point to an external website.
const _builtInInstitutionalSources = <String, Map<String, dynamic>>{
  'weekly_patterns_intro': {
    'sourceTitle': 'MindMate Wellness Guide',
    'evidenceType': 'institution_approved',
    'rightsStatus': 'original',
    'reviewStatus': 'approved',
  },
  'mood_check_in': {
    'sourceTitle': 'MindMate Wellness Guide',
    'evidenceType': 'institution_approved',
    'rightsStatus': 'original',
    'reviewStatus': 'approved',
    'actionRoute': '/mood/log',
  },
  'student_financial_wellbeing': {
    'sourceTitle': 'PACC Student Wellness Guide',
    'evidenceType': 'institution_approved',
    'rightsStatus': 'original',
    'reviewStatus': 'approved',
    'actionRoute': '/services',
  },
};

/// Admin-only catalog management for `insight_content`. Firestore rules
/// (`isPortalAdmin()`) are the authority; these checks keep data well-formed
/// and stop unverified items from being approved for the Featured card.
class AdminInsightCatalogRepository {
  AdminInsightCatalogRepository({
    AdminInsightCatalogDataSource? dataSource,
    String? Function()? currentUid,
    DateTime Function()? now,
  }) : _dataSource = dataSource ?? FirestoreAdminInsightCatalogDataSource(),
       _currentUid =
           currentUid ?? (() => FirebaseAuth.instance.currentUser?.uid),
       _now = now ?? DateTime.now;

  final AdminInsightCatalogDataSource _dataSource;
  final String? Function() _currentUid;
  final DateTime Function() _now;

  static final _idPattern = RegExp(r'^[a-z0-9_]{3,80}$');

  String? get currentUid => _currentUid();

  Future<List<InsightCardItem>> loadAllContent() async {
    final docs = await _dataSource.loadAll();
    final items = docs
        .map(InsightCardItem.fromJson)
        .where((item) => item.id.isNotEmpty)
        .toList();
    items.sort((a, b) {
      final order = a.sortOrder.compareTo(b.sortOrder);
      if (order != 0) return order;
      final aDate = a.publishedAt ?? a.updatedAt;
      final bDate = b.publishedAt ?? b.updatedAt;
      if (aDate != null && bDate != null) {
        final byDate = bDate.compareTo(aDate);
        if (byDate != 0) return byDate;
      }
      return a.title.compareTo(b.title);
    });
    return items;
  }

  Future<void> saveContent(
    InsightCardItem draft, {
    required String reviewerUid,
  }) async {
    if (!_idPattern.hasMatch(draft.id)) {
      throw const InsightCatalogValidationException(
        'Use 3-80 lowercase letters, numbers, or underscores for the ID.',
      );
    }
    if (draft.title.trim().isEmpty) {
      throw const InsightCatalogValidationException('A title is required.');
    }
    if (draft.actionRoute != null && draft.validActionRoute == null) {
      throw const InsightCatalogValidationException(
        'Choose an in-app action from the allowed list.',
      );
    }
    final trimmedUrl = draft.sourceUrl?.trim() ?? '';
    if (trimmedUrl.isNotEmpty && validInsightSourceUri(trimmedUrl) == null) {
      throw const InsightCatalogValidationException(
        'Use a full https:// link without credentials.',
      );
    }
    final status = draft.reviewStatus ?? 'draft';
    if (!insightReviewStatuses.contains(status)) {
      throw const InsightCatalogValidationException('Unknown review status.');
    }
    final now = _now();
    final data = draft.toCatalogJson()..['updatedAt'] = now;
    if (status == 'approved') {
      _requireProvenance(draft, reviewerUid);
      data['publishedAt'] = draft.publishedAt ?? now;
      data['reviewedAt'] = now;
      data['reviewedBy'] = reviewerUid;
    } else if (status == 'archived') {
      data['isActive'] = false;
    }
    await _dataSource.merge(draft.id, data);
  }

  Future<void> setReviewStatus({
    required InsightCardItem item,
    required String reviewStatus,
    required String reviewerUid,
  }) async {
    if (!insightReviewStatuses.contains(reviewStatus)) {
      throw const InsightCatalogValidationException('Unknown review status.');
    }
    final now = _now();
    final data = <String, dynamic>{
      'reviewStatus': reviewStatus,
      'updatedAt': now,
    };
    if (reviewStatus == 'approved') {
      _requireProvenance(item, reviewerUid);
      data['isActive'] = true;
      if (item.publishedAt == null) data['publishedAt'] = now;
      data['reviewedAt'] = now;
      data['reviewedBy'] = reviewerUid;
    }
    // Archived content leaves the mobile library; history is retained.
    if (reviewStatus == 'archived') data['isActive'] = false;
    await _dataSource.merge(item.id, data);
  }

  Future<void> setActive({required String id, required bool isActive}) =>
      _dataSource.merge(id, {'isActive': isActive, 'updatedAt': _now()});

  Future<void> deleteContent(String id) async {
    if (id.trim().isEmpty) {
      throw const InsightCatalogValidationException('Invalid insight ID.');
    }
    await _dataSource.delete(id);
  }

  /// Counts existing catalog documents whose missing source metadata can be
  /// filled automatically from MindMate's vetted built-in library catalog.
  int countSyncableBuiltInSources(List<InsightCardItem> existingItems) {
    final lookup = _builtInSourceLookup();
    var count = 0;
    for (final item in existingItems) {
      if (item.reviewStatus == 'archived') continue;
      if (item.provenanceGaps.isEmpty) continue;
      if (lookup.containsKey(item.id)) count++;
    }
    return count;
  }

  /// Merges verified source metadata from MindMate's vetted built-in library
  /// into existing Firestore documents that currently have missing source info.
  /// Never overwrites custom titles, subtitles, bodies, or visibility settings.
  Future<int> syncBuiltInVerifiedSources({
    required List<InsightCardItem> existingItems,
    required String reviewerUid,
  }) async {
    final lookup = _builtInSourceLookup();
    final now = _now();
    var synced = 0;

    for (final item in existingItems) {
      if (item.reviewStatus == 'archived') continue;
      if (item.provenanceGaps.isEmpty) continue;
      final seed = lookup[item.id];
      if (seed == null) continue;

      final patch = <String, dynamic>{'updatedAt': now};
      if ((item.sourceTitle ?? '').trim().isEmpty &&
          seed['sourceTitle'] is String) {
        patch['sourceTitle'] = seed['sourceTitle'];
      }
      if ((item.sourceUrl ?? '').trim().isEmpty &&
          seed['sourceUrl'] is String) {
        patch['sourceUrl'] = seed['sourceUrl'];
      }
      if (!insightEligibleEvidenceTypes.containsKey(item.evidenceType) &&
          seed['evidenceType'] is String) {
        patch['evidenceType'] = seed['evidenceType'];
      }
      if (!insightEligibleRightsStatuses.contains(item.rightsStatus) &&
          seed['rightsStatus'] is String) {
        patch['rightsStatus'] = seed['rightsStatus'];
      }
      if (item.validActionRoute == null && seed['actionRoute'] is String) {
        patch['actionRoute'] = seed['actionRoute'];
      }
      if (item.domainIds.isEmpty && seed['domainIds'] is List) {
        patch['domainIds'] = List<String>.from(seed['domainIds'] as List);
      }
      if (item.publishedAt == null) {
        patch['publishedAt'] = now;
      }

      final currentStatus = item.reviewStatus;
      final seedStatus = seed['reviewStatus'] as String?;
      if (currentStatus == null || currentStatus == 'draft') {
        if (seedStatus == 'approved' && reviewerUid.trim().isNotEmpty) {
          patch['reviewStatus'] = 'approved';
          patch['reviewedAt'] = now;
          patch['reviewedBy'] = reviewerUid;
        } else if (seedStatus == 'approved' || seedStatus == 'pending_review') {
          patch['reviewStatus'] = 'pending_review';
        }
      }

      await _dataSource.merge(item.id, patch);
      synced++;
    }

    return synced;
  }

  /// Archives multiple items (hiding them from the mobile app while preserving
  /// history). Returns the number of items archived.
  Future<int> bulkArchive(List<InsightCardItem> items) async {
    final now = _now();
    var archived = 0;
    for (final item in items) {
      if (item.reviewStatus == 'archived') continue;
      await _dataSource.merge(item.id, {
        'reviewStatus': 'archived',
        'isActive': false,
        'updatedAt': now,
      });
      archived++;
    }
    return archived;
  }

  Map<String, Map<String, dynamic>> _builtInSourceLookup() {
    final map = <String, Map<String, dynamic>>{};
    for (final seed in insightSeedContent) {
      final id = (seed['id'] ?? '').toString();
      if (id.isEmpty) continue;
      final merged = <String, dynamic>{
        ...seed,
        ...?_builtInInstitutionalSources[id],
      };
      final gaps = insightProvenanceGaps(
        sourceTitle: merged['sourceTitle'] as String?,
        sourceUrl: merged['sourceUrl'] as String?,
        evidenceType: merged['evidenceType'] as String?,
        rightsStatus: merged['rightsStatus'] as String?,
      );
      if (gaps.isEmpty) {
        map[id] = merged;
      }
    }
    return map;
  }

  void _requireProvenance(InsightCardItem item, String reviewerUid) {
    if (reviewerUid.trim().isEmpty) {
      throw const InsightCatalogValidationException(
        'Sign in again before approving content.',
      );
    }
    final gaps = item.provenanceGaps;
    if (gaps.isNotEmpty) {
      throw InsightCatalogValidationException(
        'Approval needs: ${gaps.join(', ')}.',
      );
    }
  }
}

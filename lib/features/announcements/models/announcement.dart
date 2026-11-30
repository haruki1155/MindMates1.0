import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../models/profile_roles.dart';
import '../services/facebook_embed_parser.dart';

export '../services/facebook_embed_parser.dart'
    show AnnouncementEmbedProvider, AnnouncementEmbedType;

enum AnnouncementKind { original, link }

enum AnnouncementCategory {
  careerGuidance,
  placements;

  String get label => this == careerGuidance ? 'Career Guidance' : 'Placements';
}

enum AnnouncementPostType {
  announcement,
  information;

  String get label => this == announcement ? 'Announcement' : 'Information';
}

enum AnnouncementMediaType { standard, video }

T _enumValue<T extends Enum>(List<T> values, Object? raw, T fallback) =>
    values.where((v) => v.name == raw).firstOrNull ?? fallback;

T? _nullableEnumValue<T extends Enum>(List<T> values, Object? raw) =>
    values.where((v) => v.name == raw).firstOrNull;

/// Canonical order (student, teaching, nonTeaching), matching the backend.
List<PopulationRole> canonicalAudienceRoles(Iterable<PopulationRole> roles) =>
    PopulationRole.values.where(roles.contains).toList(growable: false);

enum AnnouncementStatus { draft, published, archived }

enum AnnouncementAction { saveDraft, publish, archive }

Uri? announcementHttpUri(Object? value) {
  final uri = Uri.tryParse(value?.toString().trim() ?? '');
  return uri != null &&
          ['http', 'https'].contains(uri.scheme) &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty
      ? uri
      : null;
}

DateTime? _date(Object? value) => value is Timestamp
    ? value.toDate()
    : value is DateTime
    ? value
    : null;

class AnnouncementInput {
  const AnnouncementInput({
    required this.kind,
    this.postType = AnnouncementPostType.announcement,
    this.audienceRoles = PopulationRole.values,
    this.mediaType = AnnouncementMediaType.standard,
    this.category,
    required this.title,
    required this.body,
    this.sourceUrl = '',
    this.imageUrl = '',
    this.embedProvider,
    this.embedType,
    this.embedUrl = '',
  });
  final AnnouncementKind kind;
  final AnnouncementPostType postType;
  final List<PopulationRole> audienceRoles;
  final AnnouncementMediaType mediaType;

  /// Historical only; the backend preserves it on edits.
  final AnnouncementCategory? category;
  final String title, body, sourceUrl, imageUrl;
  final AnnouncementEmbedProvider? embedProvider;
  final AnnouncementEmbedType? embedType;
  final String embedUrl;

  bool get hasFacebookEmbed =>
      kind == AnnouncementKind.link &&
      embedProvider == AnnouncementEmbedProvider.facebook &&
      FacebookEmbedParser.isAllowedEmbedUrl(embedUrl);

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'postType': postType.name,
    'audienceRoles': canonicalAudienceRoles(
      audienceRoles,
    ).map((role) => role.storedValue).toList(),
    'mediaType': kind == AnnouncementKind.link
        ? mediaType.name
        : AnnouncementMediaType.standard.name,
    'category': ?category?.name,
    'title': title.trim(),
    'body': body.trim(),
    'sourceUrl': kind == AnnouncementKind.link ? sourceUrl.trim() : '',
    'imageUrl': imageUrl.trim(),
    if (kind == AnnouncementKind.link && embedProvider != null)
      'embedProvider': embedProvider!.name,
    if (kind == AnnouncementKind.link &&
        embedProvider != null &&
        embedType != null)
      'embedType': embedType!.name,
  };
}

class Announcement {
  const Announcement({
    required this.id,
    required this.content,
    required this.status,
    required this.revision,
    this.publishedAt,
    this.updatedAt,
  });
  final String id;
  final AnnouncementInput content;
  final AnnouncementStatus status;
  final int revision;
  final DateTime? publishedAt, updatedAt;
  String get title => content.title;
  String get body => content.body;
  String get imageUrl => content.imageUrl;
  AnnouncementPostType get postType => content.postType;
  AnnouncementMediaType get mediaType => content.mediaType;
  List<PopulationRole> get audienceRoles => content.audienceRoles;
  AnnouncementEmbedProvider? get embedProvider => content.embedProvider;
  AnnouncementEmbedType? get embedType => content.embedType;
  String get embedUrl => content.embedUrl;
  bool get hasFacebookEmbed => content.hasFacebookEmbed;
  bool get isVideo =>
      mediaType == AnnouncementMediaType.video && sourceUri != null;
  Uri? get sourceUri => content.kind == AnnouncementKind.link
      ? announcementHttpUri(content.sourceUrl)
      : null;

  factory Announcement.fromJson(String id, Map<String, dynamic> data) {
    final kind = data['kind'] == 'link'
        ? AnnouncementKind.link
        : AnnouncementKind.original;
    final sourceUrl = announcementHttpUri(data['sourceUrl'])?.toString() ?? '';
    final embedProvider = _nullableEnumValue(
      AnnouncementEmbedProvider.values,
      data['embedProvider'],
    );
    final embedType = _nullableEnumValue(
      AnnouncementEmbedType.values,
      data['embedType'],
    );
    String validEmbedUrl = '';
    if (kind == AnnouncementKind.link &&
        embedProvider == AnnouncementEmbedProvider.facebook) {
      final rawEmbedUrl = data['embedUrl']?.toString().trim() ?? '';
      if (FacebookEmbedParser.isAllowedEmbedUrl(rawEmbedUrl)) {
        validEmbedUrl = rawEmbedUrl;
      } else if (sourceUrl.isNotEmpty) {
        validEmbedUrl =
            FacebookEmbedParser.classify(
              sourceUrl,
              preferredType: embedType,
            )?.embedUrl ??
            '';
      }
    }

    return Announcement(
      id: id,
      content: AnnouncementInput(
        kind: kind,
        postType: _enumValue(
          AnnouncementPostType.values,
          data['postType'],
          AnnouncementPostType.announcement,
        ),
        audienceRoles: _audienceRoles(data['audienceRoles']),
        mediaType: _enumValue(
          AnnouncementMediaType.values,
          data['mediaType'],
          AnnouncementMediaType.standard,
        ),
        category: AnnouncementCategory.values
            .where((v) => v.name == data['category'])
            .firstOrNull,
        title: data['title']?.toString() ?? '',
        body: data['body']?.toString() ?? '',
        sourceUrl: sourceUrl,
        imageUrl: announcementHttpUri(data['imageUrl'])?.toString() ?? '',
        embedProvider: validEmbedUrl.isNotEmpty ? embedProvider : null,
        embedType: validEmbedUrl.isNotEmpty ? embedType : null,
        embedUrl: validEmbedUrl,
      ),
      status:
          AnnouncementStatus.values
              .where((v) => v.name == data['status'])
              .firstOrNull ??
          AnnouncementStatus.draft,
      revision: (data['revision'] is num)
          ? (data['revision'] as num).toInt()
          : 0,
      publishedAt: _date(data['publishedAt']),
      updatedAt: _date(data['updatedAt']),
    );
  }
}

// Legacy (pre-targeting) records reached every app-user role.
List<PopulationRole> _audienceRoles(Object? raw) {
  final roles = raw is List
      ? canonicalAudienceRoles(
          PopulationRole.values.where((role) => raw.contains(role.name)),
        )
      : const <PopulationRole>[];
  return roles.isEmpty ? PopulationRole.values : roles;
}

class AnnouncementLinkPreview {
  const AnnouncementLinkPreview({
    required this.sourceUrl,
    required this.available,
    this.metadataAvailable = false,
    this.title = '',
    this.description = '',
    this.imageUrl = '',
    this.embedProvider,
    this.embedType,
    this.embedUrl = '',
    this.suggestedMediaType,
    this.notice,
  });
  final String sourceUrl, title, description, imageUrl, embedUrl;
  final bool available;
  final bool metadataAvailable;
  final AnnouncementEmbedProvider? embedProvider;
  final AnnouncementEmbedType? embedType;
  final AnnouncementMediaType? suggestedMediaType;
  final String? notice;

  bool get hasFacebookEmbed =>
      embedProvider == AnnouncementEmbedProvider.facebook &&
      FacebookEmbedParser.isAllowedEmbedUrl(embedUrl);

  factory AnnouncementLinkPreview.fromJson(Map<String, dynamic> data) {
    final title = data['title']?.toString() ?? '';
    final description = data['description']?.toString() ?? '';
    final imageUrl = announcementHttpUri(data['imageUrl'])?.toString() ?? '';
    final embedProvider = _nullableEnumValue(
      AnnouncementEmbedProvider.values,
      data['embedProvider'],
    );
    final embedType = _nullableEnumValue(
      AnnouncementEmbedType.values,
      data['embedType'],
    );
    final rawEmbedUrl = data['embedUrl']?.toString().trim() ?? '';
    final embedUrl = FacebookEmbedParser.isAllowedEmbedUrl(rawEmbedUrl)
        ? rawEmbedUrl
        : '';
    final hasMeta =
        data['metadataAvailable'] == true ||
        title.isNotEmpty ||
        description.isNotEmpty ||
        imageUrl.isNotEmpty;
    return AnnouncementLinkPreview(
      sourceUrl: data['sourceUrl']?.toString() ?? '',
      available: data['available'] == true || embedUrl.isNotEmpty,
      metadataAvailable: hasMeta,
      title: title,
      description: description,
      imageUrl: imageUrl,
      embedProvider: embedUrl.isNotEmpty ? embedProvider : null,
      embedType: embedUrl.isNotEmpty ? embedType : null,
      embedUrl: embedUrl,
      suggestedMediaType: _nullableEnumValue(
        AnnouncementMediaType.values,
        data['suggestedMediaType'],
      ),
      notice: data['notice']?.toString().trim().isNotEmpty == true
          ? data['notice'].toString().trim()
          : null,
    );
  }
}

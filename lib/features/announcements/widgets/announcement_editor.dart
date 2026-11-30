import 'dart:async';
import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import '../../../models/profile_roles.dart';
import '../../admin/theme/admin_theme.dart';
import 'announcement_card.dart';
import 'announcement_presentation.dart';
import 'facebook_embed_view.dart';
import '../../../services/firebase/firebase_error_message.dart';
import '../data/announcement_repository.dart';
import '../models/announcement.dart';
import '../services/announcement_link_launcher.dart';
import '../services/facebook_embed_parser.dart';

class PickedAnnouncementImage {
  const PickedAnnouncementImage({
    required this.bytes,
    required this.name,
    this.mimeType,
  });

  final Uint8List bytes;
  final String name;
  final String? mimeType;
}

typedef AnnouncementCoverPicker = Future<PickedAnnouncementImage?> Function();

Future<PickedAnnouncementImage?> _defaultPickCoverImage() async {
  const group = XTypeGroup(
    label: 'Images',
    extensions: ['jpg', 'jpeg', 'png', 'webp'],
    mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
  );
  final file = await openFile(acceptedTypeGroups: const [group]);
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  return PickedAnnouncementImage(
    bytes: bytes,
    name: file.name,
    mimeType: file.mimeType,
  );
}

class AnnouncementEditor extends StatefulWidget {
  const AnnouncementEditor({
    super.key,
    required this.repository,
    this.announcement,
    this.pickCoverImage,
  });
  final AnnouncementRepository repository;
  final Announcement? announcement;
  final AnnouncementCoverPicker? pickCoverImage;
  @override
  State<AnnouncementEditor> createState() => _AnnouncementEditorState();
}

class _AnnouncementEditorState extends State<AnnouncementEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title, _body, _source, _image;
  late AnnouncementKind _kind;
  late AnnouncementPostType _postType;
  late AnnouncementMediaType _mediaType;
  late Set<PopulationRole> _audience;
  AnnouncementCategory? _category;
  bool _saving = false, _previewing = false, _audienceError = false;
  bool _uploadingImage = false;
  bool _showFacebookGuide = false;
  bool _facebookEmbedEnabled = false;
  AnnouncementEmbedType? _embedType;
  String _resolvedEmbedUrl = '';
  String? _userDisabledEmbedForUrl;
  String? _notice, _error, _imageUploadError;

  /// The preview server allows 10 requests/minute, so URL edits are debounced.
  static const _previewDebounce = Duration(milliseconds: 650);
  Timer? _debounce;
  String? _lastFetchedUrl;
  int _previewRequest = 0;

  /// Last value a preview wrote per field; a field whose text differs was edited by the publisher.
  final _autoFilled = <TextEditingController, String>{};

  @override
  void initState() {
    super.initState();
    final post = widget.announcement?.content;
    _title = TextEditingController(text: post?.title);
    _body = TextEditingController(text: post?.body);
    _source = TextEditingController(text: post?.sourceUrl);
    _image = TextEditingController(text: post?.imageUrl);
    _kind = post?.kind ?? AnnouncementKind.original;
    _postType = post?.postType ?? AnnouncementPostType.announcement;
    _mediaType = post?.mediaType ?? AnnouncementMediaType.standard;
    _audience = {...(post?.audienceRoles ?? PopulationRole.values)};
    _category = post?.category;
    if (post != null && post.hasFacebookEmbed) {
      _facebookEmbedEnabled = true;
      _embedType = post.embedType;
      _resolvedEmbedUrl = post.embedUrl;
    } else if (post != null &&
        post.kind == AnnouncementKind.link &&
        post.sourceUrl.trim().isNotEmpty &&
        FacebookEmbedParser.classify(post.sourceUrl.trim()) != null) {
      // Existing Facebook link saved without embed keeps embed disabled unless turned on.
      _userDisabledEmbedForUrl = post.sourceUrl.trim();
    }
    // Existing posts already have their details; don't spend a preview request on open.
    if (post != null && post.sourceUrl.trim().isNotEmpty) {
      _lastFetchedUrl = post.sourceUrl.trim();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final controller in [_title, _body, _source, _image]) {
      controller.dispose();
    }
    super.dispose();
  }

  FacebookEmbedMatch? get _detectedFacebookEmbed {
    if (_kind != AnnouncementKind.link) return null;
    final raw = _source.text.trim();
    if (raw.isEmpty) return null;
    final extracted = FacebookEmbedParser.extractSourceInput(raw);
    if (extracted == null) return null;
    return FacebookEmbedParser.classify(
      extracted.sourceUrl,
      preferredType: extracted.explicitEmbedType ?? _embedType,
    );
  }

  bool get _isFacebookEmbedActive =>
      _kind == AnnouncementKind.link &&
      _facebookEmbedEnabled &&
      _effectiveEmbedUrl.isNotEmpty;

  AnnouncementEmbedType? get _effectiveEmbedType =>
      _embedType ?? _detectedFacebookEmbed?.type;

  String get _effectiveEmbedUrl {
    if (FacebookEmbedParser.isAllowedEmbedUrl(_resolvedEmbedUrl)) {
      return _resolvedEmbedUrl;
    }
    return _detectedFacebookEmbed?.embedUrl ?? '';
  }

  void _syncFacebookEmbedState(
    String cleanUrl, {
    AnnouncementEmbedType? preferredType,
    bool forceEnable = false,
  }) {
    final match = FacebookEmbedParser.classify(
      cleanUrl,
      preferredType: preferredType,
    );
    if (match == null) {
      _facebookEmbedEnabled = false;
      _embedType = null;
      _resolvedEmbedUrl = '';
      _userDisabledEmbedForUrl = null;
      return;
    }
    _embedType = match.type;
    _resolvedEmbedUrl = match.embedUrl;
    if (forceEnable) {
      _userDisabledEmbedForUrl = null;
      _facebookEmbedEnabled = true;
    } else if (_userDisabledEmbedForUrl != cleanUrl) {
      _facebookEmbedEnabled = true;
    }
    if (match.type == AnnouncementEmbedType.video) {
      _mediaType = AnnouncementMediaType.video;
    }
  }

  void _sourceChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    final extracted = FacebookEmbedParser.extractSourceInput(trimmed);

    if (extracted != null && extracted.fromIframe) {
      _source.value = TextEditingValue(
        text: extracted.sourceUrl,
        selection: TextSelection.collapsed(offset: extracted.sourceUrl.length),
      );
      _syncFacebookEmbedState(
        extracted.sourceUrl,
        preferredType: extracted.explicitEmbedType,
        forceEnable: true,
      );
      _notice =
          '${(_embedType ?? AnnouncementEmbedType.post).label} embed code detected. Live preview is ready below.';
      setState(() {});
      if (_kind == AnnouncementKind.link &&
          extracted.sourceUrl != _lastFetchedUrl) {
        _debounce = Timer(_previewDebounce, () => _preview(automatic: true));
      }
      return;
    }

    if (extracted != null) {
      _syncFacebookEmbedState(extracted.sourceUrl);
    } else {
      _facebookEmbedEnabled = false;
      _embedType = null;
      _resolvedEmbedUrl = '';
    }

    if (_kind == AnnouncementKind.link &&
        announcementHttpUri(trimmed) != null &&
        trimmed != _lastFetchedUrl) {
      _debounce = Timer(_previewDebounce, () => _preview(automatic: true));
    }
    setState(() {});
  }

  bool _canFill(TextEditingController field) =>
      field.text.trim().isEmpty || _autoFilled[field] == field.text;

  void _fill(TextEditingController field, String value) {
    if (value.isEmpty || !_canFill(field)) return;
    field.text = value;
    _autoFilled[field] = value;
  }

  Future<void> _preview({bool automatic = false}) async {
    _debounce?.cancel();
    final raw = _source.text.trim();
    final extracted = FacebookEmbedParser.extractSourceInput(raw);
    if (extracted == null) {
      if (!automatic) {
        setState(
          () => _error = FacebookEmbedParser.isIframeSnippet(raw)
              ? 'Only official Facebook Embed codes or http/https links are supported.'
              : 'Enter a valid http or https source link.',
        );
      }
      return;
    }
    final requestInput = raw;
    final cleanUrl = extracted.sourceUrl;
    if (extracted.fromIframe && _source.text.trim() != cleanUrl) {
      _source.value = TextEditingValue(
        text: cleanUrl,
        selection: TextSelection.collapsed(offset: cleanUrl.length),
      );
      _syncFacebookEmbedState(
        cleanUrl,
        preferredType: extracted.explicitEmbedType,
        forceEnable: true,
      );
    }

    if (automatic && requestInput == _lastFetchedUrl) return;
    _lastFetchedUrl = requestInput;
    final request = ++_previewRequest;
    setState(() {
      _previewing = true;
      _error = null;
      if (!_isFacebookEmbedActive) _notice = null;
    });
    bool current() =>
        mounted &&
        request == _previewRequest &&
        (_source.text.trim() == requestInput ||
            _source.text.trim() == cleanUrl) &&
        _kind == AnnouncementKind.link;

    try {
      final preview = await widget.repository.previewLink(requestInput);
      if (!current()) return;
      setState(() {
        // If backend unwrapped a Facebook share shortlink into a canonical
        // permalink, upgrade the field cleanly so the saved link is durable.
        if (preview.sourceUrl.isNotEmpty &&
            preview.hasFacebookEmbed &&
            preview.sourceUrl != _source.text.trim()) {
          _source.value = TextEditingValue(
            text: preview.sourceUrl,
            selection: TextSelection.collapsed(
              offset: preview.sourceUrl.length,
            ),
          );
          _lastFetchedUrl = preview.sourceUrl;
        }
        if (preview.hasFacebookEmbed) {
          _embedType = preview.embedType ?? _embedType;
          _resolvedEmbedUrl = preview.embedUrl;
          if (_userDisabledEmbedForUrl != _source.text.trim()) {
            _facebookEmbedEnabled = true;
          }
        }
        if (preview.suggestedMediaType == AnnouncementMediaType.video) {
          _mediaType = AnnouncementMediaType.video;
        }
        _fill(_title, preview.title);
        _fill(_body, preview.description);
        _fill(_image, preview.imageUrl);
        if (preview.notice != null) {
          _notice = preview.notice;
        } else if (preview.available) {
          _notice =
              'Preview loaded. Review and edit before publishing. Your edits were kept.';
        } else {
          _notice = 'Preview unavailable. Enter the details manually.';
        }
      });
    } catch (error) {
      if (current()) {
        final limited =
            error is FirebaseException && error.code == 'resource-exhausted';
        setState(
          () => _notice = limited
              ? 'Too many preview requests. Wait a minute and tap Load preview, or enter the details manually.'
              : _isFacebookEmbedActive
              ? 'Live Facebook preview is ready below. Add a headline (description is optional).'
              : 'Preview unavailable. Enter the details manually.',
        );
      }
    } finally {
      if (mounted && request == _previewRequest) {
        setState(() => _previewing = false);
      }
    }
  }

  String? _resolveImageExtension(String fileName, String? mimeType) {
    final lowerName = fileName.toLowerCase();
    for (final ext in ['jpg', 'jpeg', 'png', 'webp']) {
      if (lowerName.endsWith('.$ext')) return ext;
    }
    return switch (mimeType?.toLowerCase()) {
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      'image/webp' => 'webp',
      _ => null,
    };
  }

  String _contentTypeForExt(String ext) => switch (ext) {
    'png' => 'image/png',
    'webp' => 'image/webp',
    _ => 'image/jpeg',
  };

  Future<void> _uploadCoverImage() async {
    if (_saving || _uploadingImage) return;
    setState(() => _imageUploadError = null);
    try {
      final picked = await (widget.pickCoverImage ?? _defaultPickCoverImage)();
      if (picked == null || !mounted) return;
      if (picked.bytes.isEmpty) {
        setState(() => _imageUploadError = 'Selected image file is empty.');
        return;
      }
      if (picked.bytes.length > AnnouncementRepository.maxCoverImageBytes) {
        setState(
          () => _imageUploadError = 'Choose an image that is 5 MB or smaller.',
        );
        return;
      }
      final ext = _resolveImageExtension(picked.name, picked.mimeType);
      if (ext == null) {
        setState(() => _imageUploadError = 'Use a JPG, PNG, or WebP image.');
        return;
      }
      setState(() => _uploadingImage = true);
      final url = await widget.repository.uploadCoverImage(
        bytes: picked.bytes,
        extension: ext,
        contentType: _contentTypeForExt(ext),
      );
      if (!mounted) return;
      setState(() {
        _image.text = url;
        _autoFilled.remove(_image);
        _imageUploadError = null;
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _imageUploadError =
              'Could not upload image. ${FirebaseErrorMessage.describe(error, fallback: 'Please retry or paste an image URL.')}',
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  void _selectKind(AnnouncementKind kind) => setState(() {
    _kind = kind;
    _notice = null;
    if (kind == AnnouncementKind.original) {
      _debounce?.cancel();
      _mediaType = AnnouncementMediaType.standard;
      _facebookEmbedEnabled = false;
      _embedType = null;
      _resolvedEmbedUrl = '';
    } else if (_source.text.trim().isNotEmpty) {
      _syncFacebookEmbedState(_source.text.trim());
    }
  });

  AnnouncementInput _buildInput() {
    final extracted = _kind == AnnouncementKind.link
        ? FacebookEmbedParser.extractSourceInput(_source.text.trim())
        : null;
    final cleanSource = _kind == AnnouncementKind.link
        ? (extracted?.sourceUrl ?? _source.text.trim())
        : '';
    final embedActive = _isFacebookEmbedActive;
    return AnnouncementInput(
      kind: _kind,
      postType: _postType,
      audienceRoles: canonicalAudienceRoles(_audience),
      mediaType: _kind == AnnouncementKind.link
          ? _mediaType
          : AnnouncementMediaType.standard,
      category: _category,
      title: _title.text,
      body: _body.text,
      sourceUrl: cleanSource,
      imageUrl: _image.text,
      embedProvider: embedActive ? AnnouncementEmbedProvider.facebook : null,
      embedType: embedActive ? _effectiveEmbedType : null,
      embedUrl: embedActive ? _effectiveEmbedUrl : '',
    );
  }

  void _openPreviewDialog() {
    final input = _buildInput();
    final previewPost = Announcement(
      id: widget.announcement?.id ?? 'draft-preview',
      content: AnnouncementInput(
        kind: input.kind,
        postType: input.postType,
        audienceRoles: input.audienceRoles,
        mediaType: input.mediaType,
        category: input.category,
        title: input.title.trim().isEmpty
            ? 'Untitled announcement'
            : input.title.trim(),
        body: input.body.trim(),
        sourceUrl: input.sourceUrl,
        imageUrl: input.imageUrl,
        embedProvider: input.embedProvider,
        embedType: input.embedType,
        embedUrl: input.embedUrl,
      ),
      status: widget.announcement?.status ?? AnnouncementStatus.draft,
      revision: widget.announcement?.revision ?? 0,
      publishedAt: DateTime.now(),
    );
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460, maxHeight: 740),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Mobile announcement preview',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close preview',
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Theme(
                    data: announcementMobileTheme(Theme.of(dialogContext)),
                    child: AnnouncementCard(
                      announcement: previewPost,
                      fullScreen: true,
                      autoLoadEmbed: true,
                      onOpenContent: previewPost.sourceUri == null
                          ? null
                          : () =>
                                openAnnouncementSource(previewPost.sourceUri!),
                      onOpenExternal: previewPost.sourceUri == null
                          ? null
                          : () =>
                                openAnnouncementSource(previewPost.sourceUri!),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save(AnnouncementAction action) async {
    // Saving never waits on, or races with, a link preview.
    _debounce?.cancel();
    _previewRequest++;
    _previewing = false;
    final formValid = _form.currentState!.validate();
    setState(() => _audienceError = _audience.isEmpty);
    if (!formValid || _audience.isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.save(
        id: widget.announcement?.id,
        expectedRevision: widget.announcement?.revision ?? 0,
        action: action,
        post: _buildInput(),
      );
      if (mounted) {
        final wasPublished =
            widget.announcement?.status == AnnouncementStatus.published;
        final feedback = switch (action) {
          AnnouncementAction.publish =>
            wasPublished
                ? 'Announcement changes published.'
                : 'Announcement published. Eligible app users will be notified.',
          AnnouncementAction.saveDraft => 'Announcement draft saved.',
          AnnouncementAction.archive => 'Announcement archived.',
        };
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(feedback)));
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error =
              'Unable to save. ${FirebaseErrorMessage.describe(error, fallback: 'Please retry. If this post changed, reopen it before saving.')}',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toggleAudience(PopulationRole role) {
    if (_saving) return;
    setState(() {
      if (_audience.contains(role)) {
        _audience.remove(role);
      } else {
        _audience.add(role);
      }
      if (_audience.isNotEmpty) _audienceError = false;
    });
  }

  Widget _editorSection({
    required String step,
    required String title,
    required String description,
    required List<Widget> children,
  }) => Card(
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: AdminColors.border),
    ),
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AdminColors.accentFaint,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  step,
                  style: const TextStyle(
                    color: AdminColors.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AdminColors.ink,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: const TextStyle(
                        color: AdminColors.muted,
                        fontSize: 15,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          ...children,
        ],
      ),
    ),
  );

  Widget _fieldLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        color: AdminColors.ink,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _selectionGrid({
    required int maxColumns,
    required List<Widget> Function(double width) buildPanels,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 12.0;
      const minPanelWidth = 220.0;
      final availableWidth = constraints.maxWidth.isFinite
          ? constraints.maxWidth
          : minPanelWidth * maxColumns;
      final columns = (availableWidth / (minPanelWidth + gap))
          .floor()
          .clamp(1, maxColumns)
          .toInt();
      final panelWidth = (availableWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: buildPanels(panelWidth),
      );
    },
  );

  Widget _selectionPanel({
    required double width,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool selected,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final radius = BorderRadius.circular(14);
    return SizedBox(
      width: width,
      child: Semantics(
        button: true,
        enabled: enabled,
        selected: selected,
        label: '$title, $subtitle',
        child: Opacity(
          opacity: enabled ? 1 : 0.6,
          child: Material(
            type: MaterialType.transparency,
            borderRadius: radius,
            child: InkWell(
              onTap: enabled ? onTap : null,
              borderRadius: radius,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                constraints: const BoxConstraints(minHeight: 100),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: selected
                      ? AdminColors.accentFaint
                      : AdminColors.surface,
                  borderRadius: radius,
                  border: Border.all(
                    color: selected
                        ? AdminColors.accentStrong
                        : AdminColors.border,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected
                            ? AdminColors.accentSoft
                            : AdminColors.surfaceMuted,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 22, color: AdminColors.ink),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              color: AdminColors.ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            subtitle,
                            style: const TextStyle(
                              color: AdminColors.muted,
                              fontSize: 14,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      selected ? Icons.check_circle : Icons.circle_outlined,
                      size: 22,
                      color: selected
                          ? AdminColors.accentStrong
                          : AdminColors.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _audienceDescription(PopulationRole role) => switch (role) {
    PopulationRole.student => 'Student app users',
    PopulationRole.teaching => 'Teaching personnel',
    PopulationRole.nonTeaching => 'Non-Teaching personnel',
  };

  @override
  Widget build(BuildContext context) {
    final baseTheme = AdminTheme.data;
    final editorTheme = baseTheme.copyWith(
      visualDensity: VisualDensity.standard,
      textTheme: baseTheme.textTheme.copyWith(
        bodyLarge: baseTheme.textTheme.bodyLarge?.copyWith(fontSize: 16),
        bodyMedium: baseTheme.textTheme.bodyMedium?.copyWith(fontSize: 15),
        bodySmall: baseTheme.textTheme.bodySmall?.copyWith(fontSize: 14),
        titleMedium: baseTheme.textTheme.titleMedium?.copyWith(fontSize: 18),
        labelLarge: baseTheme.textTheme.labelLarge?.copyWith(fontSize: 15),
        labelMedium: baseTheme.textTheme.labelMedium?.copyWith(fontSize: 14),
      ),
      inputDecorationTheme: baseTheme.inputDecorationTheme.copyWith(
        isDense: false,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 18,
        ),
        labelStyle: const TextStyle(
          color: AdminColors.muted,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        helperStyle: const TextStyle(
          color: AdminColors.muted,
          fontSize: 14,
          height: 1.4,
        ),
      ),
      chipTheme: baseTheme.chipTheme.copyWith(
        labelStyle: const TextStyle(
          color: AdminColors.ink,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
    );
    return Theme(
      data: editorTheme,
      child: Builder(builder: (context) => _buildEditor(context)),
    );
  }

  Widget _buildEditor(BuildContext context) {
    final detectedFacebook = _detectedFacebookEmbed;
    final destinationUri = announcementHttpUri(_source.text);
    final isExpiringFbImage = FacebookEmbedParser.isExpiringFacebookCdnImageUrl(
      _image.text,
    );

    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.announcement == null
                ? 'New announcement'
                : 'Edit announcement',
          ),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 40),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Share an update',
                        style: Theme.of(
                          context,
                        ).textTheme.headlineLarge?.copyWith(fontSize: 32),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Choose who should see this post, then add clear details or paste a Facebook Share link / Embed code.',
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 28),
                      _editorSection(
                        step: '1',
                        title: 'Publishing options',
                        description:
                            'Choose a post type, audience, and source format.',
                        children: [
                          _fieldLabel('Post type'),
                          _selectionGrid(
                            maxColumns: 2,
                            buildPanels: (width) => [
                              for (final type in AnnouncementPostType.values)
                                _selectionPanel(
                                  width: width,
                                  title: type.label,
                                  subtitle:
                                      type == AnnouncementPostType.announcement
                                      ? 'Share a specific announcement or update.'
                                      : 'Share helpful or general information.',
                                  icon:
                                      type == AnnouncementPostType.announcement
                                      ? Icons.campaign_outlined
                                      : Icons.info_outline,
                                  selected: _postType == type,
                                  enabled: !_saving,
                                  onTap: () => setState(() => _postType = type),
                                ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          _fieldLabel('Audience'),
                          Text(
                            'Select one or more groups. People see posts addressed to their role.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 12),
                          _selectionGrid(
                            maxColumns: 3,
                            buildPanels: (width) => [
                              for (final role in PopulationRole.values)
                                _selectionPanel(
                                  width: width,
                                  title: role.label,
                                  subtitle: _audienceDescription(role),
                                  icon: switch (role) {
                                    PopulationRole.student =>
                                      Icons.school_outlined,
                                    PopulationRole.teaching =>
                                      Icons.cast_for_education_outlined,
                                    PopulationRole.nonTeaching =>
                                      Icons.work_outline,
                                  },
                                  selected: _audience.contains(role),
                                  enabled: !_saving,
                                  onTap: () => _toggleAudience(role),
                                ),
                            ],
                          ),
                          if (_audienceError) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  size: 18,
                                  color: Theme.of(context).colorScheme.error,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Select at least one audience.',
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.error,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 24),
                          _fieldLabel('Post source'),
                          Text(
                            'Write an original post or link to a website or public Facebook post.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              for (final kind in AnnouncementKind.values)
                                ChoiceChip(
                                  label: Text(
                                    kind == AnnouncementKind.original
                                        ? 'Original post'
                                        : 'Linked post',
                                  ),
                                  selected: _kind == kind,
                                  onSelected: _saving
                                      ? null
                                      : (_) => _selectKind(kind),
                                ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          _fieldLabel('Media'),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              for (final media in AnnouncementMediaType.values)
                                ChoiceChip(
                                  label: Text(
                                    media == AnnouncementMediaType.video
                                        ? 'Video'
                                        : 'Standard',
                                  ),
                                  selected:
                                      _kind == AnnouncementKind.link &&
                                          _mediaType == media ||
                                      _kind == AnnouncementKind.original &&
                                          media ==
                                              AnnouncementMediaType.standard,
                                  onSelected: _saving
                                      ? null
                                      : (_) => setState(() {
                                          _mediaType = media;
                                          if (media ==
                                              AnnouncementMediaType.video) {
                                            _kind = AnnouncementKind.link;
                                          }
                                        }),
                                ),
                            ],
                          ),
                          if (_kind == AnnouncementKind.link) ...[
                            const SizedBox(height: 20),
                            TextFormField(
                              controller: _source,
                              onChanged: _sourceChanged,
                              enabled: !_saving,
                              keyboardType: TextInputType.url,
                              style: Theme.of(context).textTheme.bodyLarge,
                              decoration: InputDecoration(
                                labelText: 'Source link',
                                hintText:
                                    'https://www.facebook.com/UCUPACC/posts/... or paste Facebook <iframe> embed code',
                                helperText:
                                    _mediaType == AnnouncementMediaType.video
                                    ? 'Paste a video link, Facebook Share link, or Facebook Embed code.'
                                    : 'Paste any link, a Facebook Share link, or Facebook Embed (<iframe>) code.',
                              ),
                              maxLength: 2048,
                              validator: (v) {
                                final raw = v?.trim() ?? '';
                                if (FacebookEmbedParser.extractSourceInput(
                                      raw,
                                    ) !=
                                    null) {
                                  return null;
                                }
                                if (FacebookEmbedParser.isIframeSnippet(raw)) {
                                  return 'Only official Facebook Embed codes or http/https links are supported.';
                                }
                                return 'Enter a valid http or https link.';
                              },
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 12,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: _previewing || _saving
                                      ? null
                                      : _preview,
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  icon: _previewing
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.link),
                                  label: Text(
                                    _previewing
                                        ? 'Loading preview…'
                                        : 'Load preview',
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () => setState(
                                    () => _showFacebookGuide =
                                        !_showFacebookGuide,
                                  ),
                                  icon: Icon(
                                    _showFacebookGuide
                                        ? Icons.expand_less
                                        : Icons.help_outline,
                                    size: 18,
                                  ),
                                  label: const Text('How to embed from Facebook'),
                                ),
                                if (destinationUri != null)
                                  Text(
                                    'Destination: ${destinationUri.host}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyMedium,
                                  ),
                              ],
                            ),
                            if (_showFacebookGuide)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: AdminColors.accentFaint,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AdminColors.border,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Two easy ways to publish a public Facebook post:',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      const SizedBox(height: 6),
                                      const Text(
                                        '1. Share link: Tap Share → Copy link on a public Facebook post, video, reel, or page and paste it above.',
                                      ),
                                      const SizedBox(height: 4),
                                      const Text(
                                        '2. Embed code (most reliable): On Facebook desktop, click ⋯ on the post → Embed → Copy Code, then paste the entire <iframe> code into Source link above. MindMate extracts the link automatically.',
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (detectedFacebook != null) ...[
                              const SizedBox(height: 16),
                              Material(
                                color: AdminColors.surfaceMuted,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: const BorderSide(
                                    color: AdminColors.border,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: SwitchListTile(
                                  value: _facebookEmbedEnabled,
                                  onChanged: _saving
                                      ? null
                                      : (enabled) => setState(() {
                                          _facebookEmbedEnabled = enabled;
                                          _userDisabledEmbedForUrl = enabled
                                              ? null
                                              : _source.text.trim();
                                        }),
                                  title: Text(
                                    'Embed ${(_effectiveEmbedType ?? detectedFacebook.type).label} in app',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: const Text(
                                    'Display the live public Facebook post inside MindMate (description becomes optional).',
                                  ),
                                ),
                              ),
                            ],
                            if (_isFacebookEmbedActive) ...[
                              const SizedBox(height: 16),
                              FacebookEmbedView(
                                key: ValueKey('editor-fb-$_effectiveEmbedUrl'),
                                embedUrl: _effectiveEmbedUrl,
                                sourceUrl: _source.text.trim(),
                                embedType:
                                    _effectiveEmbedType ??
                                    AnnouncementEmbedType.post,
                                height: 420,
                                onOpenExternal: destinationUri == null
                                    ? null
                                    : () => openAnnouncementSource(
                                        destinationUri,
                                      ),
                              ),
                            ],
                          ],
                          AnimatedSwitcher(
                            duration: announcementTransitionDuration(context),
                            child: _notice == null
                                ? const SizedBox.shrink()
                                : Padding(
                                    padding: const EdgeInsets.only(top: 16),
                                    child: AnnouncementStatusPanel(
                                      key: ValueKey(_notice),
                                      icon: Icons.info_outline,
                                      title: 'Link preview',
                                      message: _notice!,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      _editorSection(
                        step: '2',
                        title: 'Announcement content',
                        description: _isFacebookEmbedActive
                            ? 'Add a clear headline. Description and cover image are optional because the live Facebook post is embedded.'
                            : 'Write a clear title and description. Upload a cover image or paste an image URL if you have one.',
                        children: [
                          TextFormField(
                            controller: _title,
                            enabled: !_saving,
                            style: Theme.of(context).textTheme.bodyLarge,
                            decoration: const InputDecoration(
                              labelText: 'Title',
                              helperText:
                                  'Use a short headline that tells readers what the post is about.',
                            ),
                            maxLength: 160,
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'Enter a title.'
                                : null,
                          ),
                          const SizedBox(height: 22),
                          TextFormField(
                            controller: _body,
                            enabled: !_saving,
                            style: Theme.of(context).textTheme.bodyLarge,
                            decoration: InputDecoration(
                              labelText: 'Description',
                              alignLabelWithHint: true,
                              helperText: _isFacebookEmbedActive
                                  ? 'Optional for Facebook embeds. Add extra campus notes or leave blank.'
                                  : 'Add the details, dates, or next steps readers need.',
                            ),
                            minLines: _isFacebookEmbedActive ? 3 : 5,
                            maxLines: 12,
                            maxLength: 10000,
                            validator: (v) {
                              if (_isFacebookEmbedActive) return null;
                              return v == null || v.trim().isEmpty
                                  ? 'Enter a description.'
                                  : null;
                            },
                          ),
                          const SizedBox(height: 22),
                          TextFormField(
                            controller: _image,
                            enabled: !_saving && !_uploadingImage,
                            keyboardType: TextInputType.url,
                            style: Theme.of(context).textTheme.bodyLarge,
                            decoration: InputDecoration(
                              labelText: 'Image URL (optional)',
                              helperText:
                                  _kind == AnnouncementKind.link &&
                                      _mediaType == AnnouncementMediaType.video
                                  ? 'Upload a thumbnail or paste an image URL for the video.'
                                  : 'Upload a cover image below or paste a direct image URL.',
                            ),
                            maxLength: 2048,
                            onChanged: (_) => setState(() {}),
                            validator: (v) =>
                                v != null &&
                                    v.trim().isNotEmpty &&
                                    announcementHttpUri(v) == null
                                ? 'Enter a valid image URL.'
                                : null,
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _saving || _uploadingImage
                                    ? null
                                    : _uploadCoverImage,
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(48, 46),
                                ),
                                icon: _uploadingImage
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.upload_file_outlined),
                                label: Text(
                                  _uploadingImage
                                      ? 'Uploading image…'
                                      : 'Upload cover image',
                                ),
                              ),
                              if (_image.text.trim().isNotEmpty)
                                TextButton.icon(
                                  onPressed: _saving || _uploadingImage
                                      ? null
                                      : () => setState(() {
                                          _image.clear();
                                          _autoFilled.remove(_image);
                                          _imageUploadError = null;
                                        }),
                                  icon: const Icon(Icons.close, size: 18),
                                  label: const Text('Remove image'),
                                ),
                              Text(
                                'JPG, PNG, or WebP · up to 5 MB',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                          if (_imageUploadError != null) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  size: 18,
                                  color: Theme.of(context).colorScheme.error,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _imageUploadError!,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.error,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (isExpiringFbImage) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AdminColors.accentFaint,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AdminColors.border),
                              ),
                              child: const Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.schedule_outlined, size: 18),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Facebook CDN image links (fbcdn.net) can expire after a few days. Upload a cover image for lasting display, or remove it if you are using the live Facebook embed.',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (announcementHttpUri(_image.text) != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.network(
                                  _image.text.trim(),
                                  height: 220,
                                  width: double.infinity,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) => Container(
                                    height: 96,
                                    alignment: Alignment.center,
                                    color: AdminColors.surfaceMuted,
                                    child: Text(
                                      'Image unavailable. The post can still be published.',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodyMedium,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      _editorSection(
                        step: '3',
                        title: 'Review and publish',
                        description:
                            'Preview how this post will look to app users, then save a draft or publish it.',
                        children: [
                          if (_error != null) ...[
                            AnnouncementStatusPanel(
                              icon: Icons.error_outline,
                              title: 'Changes not published',
                              message: _error!,
                            ),
                            const SizedBox(height: 16),
                          ],
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _saving ? null : _openPreviewDialog,
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(48, 52),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                  ),
                                ),
                                icon: const Icon(Icons.visibility_outlined),
                                label: const Text('Preview card'),
                              ),
                              if (widget.announcement?.status !=
                                  AnnouncementStatus.published)
                                OutlinedButton(
                                  onPressed: _saving
                                      ? null
                                      : () =>
                                            _save(AnnouncementAction.saveDraft),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(48, 52),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 22,
                                    ),
                                  ),
                                  child: const Text('Save draft'),
                                ),
                              FilledButton.icon(
                                onPressed: _saving
                                    ? null
                                    : () => _save(AnnouncementAction.publish),
                                icon: _saving
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          semanticsLabel: 'Saving announcement',
                                        ),
                                      )
                                    : const Icon(Icons.campaign_outlined),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(48, 52),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                  ),
                                ),
                                label: Text(
                                  _saving
                                      ? 'Saving…'
                                      : widget.announcement?.status ==
                                            AnnouncementStatus.published
                                      ? 'Publish changes'
                                      : 'Publish announcement',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

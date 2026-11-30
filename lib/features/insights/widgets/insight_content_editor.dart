import 'package:flutter/material.dart';

import '../../../repositories/insights_seed_data.dart';
import '../data/admin_insight_catalog_repository.dart';
import '../models/insights_models.dart';
import '../services/insight_link_launcher.dart';
import '../theme/insights_admin_theme.dart';

const insightTargetRoleLabels = {
  'all': 'Everyone',
  'student': 'Student',
  'teaching': 'Teaching',
  'nonTeaching': 'Non-Teaching',
};

const insightDomainIds = [
  'academicStress',
  'financialWellbeing',
  'socialAdjustment',
  'workplaceStress',
  'professionalSupport',
  'professionalWellbeing',
  'workplaceResponsibilities',
  'workplaceSupport',
  'workplaceWellbeing',
  'sleepRest',
  'emotionalWellbeing',
];

const _sections = {
  'latest': 'The latest (Newest feed)',
  'wellbeing_101': 'Mental Wellbeing 101',
  'recommended': 'Recommended for you',
  'patterns': 'Your mental health patterns',
};

const _rightsLabels = {
  'original': 'Original MindMate summary',
  'open_license': 'Open license',
  'permission_granted': 'Permission granted',
};

const _defaultCampusAuthor = 'PACC Wellness Team';

enum _InsightSourceMode { institutionOriginal, externalSource }

/// Create or edit one `insight_content` document. Pops `true` after a save.
class InsightContentEditor extends StatefulWidget {
  const InsightContentEditor({super.key, required this.repository, this.item});

  final AdminInsightCatalogRepository repository;
  final InsightCardItem? item;

  @override
  State<InsightContentEditor> createState() => _InsightContentEditorState();
}

class _InsightContentEditorState extends State<InsightContentEditor> {
  final _formKey = GlobalKey<FormState>();
  late final InsightCardItem? _original = widget.item;
  late final _id = TextEditingController(text: _original?.id ?? '');
  late final _title = TextEditingController(text: _original?.title ?? '');
  late final _subtitle = TextEditingController(text: _original?.subtitle ?? '');
  late final _body = TextEditingController(text: _original?.body ?? '');
  late final _categoryLabel = TextEditingController(
    text: _original?.category ?? '',
  );
  late final _tags = TextEditingController(
    text: _original?.tags.join(', ') ?? '',
  );
  late final _sortOrder = TextEditingController(
    text: '${_original?.sortOrder ?? 0}',
  );
  late final _sourceTitle = TextEditingController(
    text: _original?.sourceTitle ?? (_isNew ? _defaultCampusAuthor : ''),
  );
  late final _sourceUrl = TextEditingController(
    text: _original?.sourceUrl ?? '',
  );
  late String _categoryId = _known(
    _original?.categoryId,
    insightSeedCategories.map((c) => c['id'] as String),
  );
  late String _sectionId = _known(_original?.sectionId, _sections.keys);
  late bool _isActive = _original?.isActive ?? true;
  late Set<String> _roles =
      _original != null && _original.targetRoles.isNotEmpty
      ? {..._original.targetRoles}
      : {'all'};
  late final Set<String> _domains = {...?_original?.domainIds};
  late String? _actionRoute = _original?.validActionRoute;
  late _InsightSourceMode? _sourceMode = _initialSourceMode(_original);
  late String? _evidenceType = _initialEvidenceType(_original);
  late String? _rightsStatus = _initialRightsStatus(_original);
  late String _reviewStatus =
      insightReviewStatuses.contains(_original?.reviewStatus)
      ? _original!.reviewStatus!
      : (_isNew ? 'approved' : 'draft');
  bool _idEdited = false;
  bool _saving = false;
  bool _savingDraft = false;
  String? _error;

  bool get _isNew => _original == null;

  static _InsightSourceMode? _initialSourceMode(InsightCardItem? item) {
    if (item == null) return _InsightSourceMode.institutionOriginal;
    if (item.isInstitutionOriginal) {
      return _InsightSourceMode.institutionOriginal;
    }
    final hasAnySourceData =
        (item.sourceTitle ?? '').trim().isNotEmpty ||
        (item.sourceUrl ?? '').trim().isNotEmpty ||
        (item.evidenceType ?? '').trim().isNotEmpty ||
        (item.rightsStatus ?? '').trim().isNotEmpty;
    return hasAnySourceData ? _InsightSourceMode.externalSource : null;
  }

  static String? _initialEvidenceType(InsightCardItem? item) {
    if (item == null) return 'institution_approved';
    return insightEligibleEvidenceTypes.containsKey(item.evidenceType)
        ? item.evidenceType
        : null;
  }

  static String? _initialRightsStatus(InsightCardItem? item) {
    if (item == null) return 'original';
    return insightEligibleRightsStatuses.contains(item.rightsStatus)
        ? item.rightsStatus
        : null;
  }

  static String _known(String? value, Iterable<String> options) =>
      options.contains(value) ? value! : options.first;

  List<String> get _gaps => insightProvenanceGaps(
    sourceTitle: _sourceTitle.text,
    sourceUrl: _sourceUrl.text,
    evidenceType: _evidenceType,
    rightsStatus: _rightsStatus,
  );

  bool get _isInstitutionMode =>
      _sourceMode == _InsightSourceMode.institutionOriginal;

  @override
  void dispose() {
    for (final controller in [
      _id,
      _title,
      _subtitle,
      _body,
      _categoryLabel,
      _tags,
      _sortOrder,
      _sourceTitle,
      _sourceUrl,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  static String _slugify(String value) {
    final slug = value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return slug.length > 80 ? slug.substring(0, 80) : slug;
  }

  void _onTitleChanged(String value) {
    if (!_isNew || _idEdited) return;
    _id.text = _slugify(value);
    setState(() {});
  }

  void _selectSourceMode(_InsightSourceMode mode) {
    setState(() {
      _sourceMode = mode;
      _error = null;
      if (mode == _InsightSourceMode.institutionOriginal) {
        _evidenceType = 'institution_approved';
        _rightsStatus = 'original';
        if (_sourceTitle.text.trim().isEmpty) {
          _sourceTitle.text = _defaultCampusAuthor;
        }
      } else {
        if (_evidenceType == null || _evidenceType == 'institution_approved') {
          _evidenceType = 'official_guideline';
        }
        _rightsStatus ??= 'original';
        if (_sourceTitle.text.trim() == _defaultCampusAuthor) {
          _sourceTitle.clear();
        }
      }
    });
  }

  String? _trimOrNull(String value) =>
      value.trim().isEmpty ? null : value.trim();

  String _resolvedDocumentId() {
    final explicit = _id.text.trim();
    if (explicit.length >= 3) return explicit;
    if (!_isNew) return explicit;
    final fromTitle = _slugify(_title.text);
    if (fromTitle.length >= 3) return fromTitle;
    return 'insight_${DateTime.now().millisecondsSinceEpoch}';
  }

  InsightCardItem _buildItem({
    required String reviewStatus,
    required bool isActive,
  }) {
    final original = _original;
    final category = insightSeedCategories.firstWhere(
      (c) => c['id'] == _categoryId,
    );
    return InsightCardItem(
      id: _resolvedDocumentId(),
      title: _title.text.trim(),
      subtitle: _subtitle.text.trim(),
      body: _trimOrNull(_body.text),
      category: _trimOrNull(_categoryLabel.text) ?? category['label'] as String,
      categoryId: _categoryId,
      sectionId: _sectionId,
      imageAsset: original?.imageAsset ?? '',
      publishedAt: original?.publishedAt ?? DateTime.now(),
      contentType: original?.contentType ?? 'article',
      source: original?.source ?? 'MindMate',
      videoUrl: original?.videoUrl,
      thumbnailUrl: original?.thumbnailUrl,
      durationLabel: original?.durationLabel,
      tags: _tags.text
          .split(',')
          .map((tag) => tag.trim())
          .where((tag) => tag.isNotEmpty)
          .toList(),
      sortOrder: int.tryParse(_sortOrder.text.trim()) ?? 0,
      isActive: isActive,
      targetRoles: _roles.isEmpty ? const ['all'] : _roles.toList(),
      domainIds: _domains.toList(),
      actionRoute: _actionRoute,
      sourceTitle: _trimOrNull(_sourceTitle.text),
      sourceUrl: _trimOrNull(_sourceUrl.text),
      evidenceType: _evidenceType,
      rightsStatus: _rightsStatus,
      reviewStatus: reviewStatus,
      reviewedAt: original?.reviewedAt,
      reviewedBy: original?.reviewedBy,
    );
  }

  Future<void> _save({required bool publish}) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final gaps = _gaps;
    if (publish && gaps.isNotEmpty) {
      setState(() {
        _error =
            'To publish now, complete: ${gaps.join(', ')} — or switch to "Original PACC / MindMate Guide" or save as a draft.';
      });
      return;
    }

    final targetStatus = publish ? 'approved' : 'draft';
    final targetActive = publish ? _isActive : false;

    setState(() {
      _saving = true;
      _savingDraft = !publish;
      _error = null;
    });
    try {
      await widget.repository.saveContent(
        _buildItem(reviewStatus: targetStatus, isActive: targetActive),
        reviewerUid: widget.repository.currentUid ?? '',
      );
      if (mounted) Navigator.of(context).pop(true);
    } on InsightCatalogValidationException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Unable to save. Check access and retry.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _savingDraft = false;
        });
      }
    }
  }

  Future<void> _testLink() async {
    final uri = validInsightSourceUri(_sourceUrl.text);
    final messenger = ScaffoldMessenger.of(context);
    if (uri == null || !await openInsightSource(uri)) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Enter a valid https:// link to test.')),
      );
    }
  }

  void _toggleRole(String role, bool selected) {
    setState(() {
      if (role == 'all') {
        _roles = selected ? {'all'} : {};
      } else {
        _roles = {..._roles}..remove('all');
        selected ? _roles.add(role) : _roles.remove(role);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final gaps = _gaps;
    if (_reviewStatus == 'approved' && gaps.isNotEmpty) {
      _reviewStatus = 'pending_review';
    }
    final readyToPublish = gaps.isEmpty;

    return Theme(
      data: InsightsAdminTheme.data,
      child: Scaffold(
        key: const Key('insight_editor_scaffold'),
        backgroundColor: InsightsAdminColors.canvas,
        appBar: AppBar(
          title: Text(
            _isNew ? 'New insight' : 'Edit insight',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: InsightsAdminColors.navy,
            ),
          ),
          backgroundColor: InsightsAdminColors.surface,
          foregroundColor: InsightsAdminColors.navy,
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: SizedBox(
              height: 1,
              width: double.infinity,
              child: ColoredBox(color: InsightsAdminColors.cardBorder),
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InsightsStatusPill.active(_isActive),
                  const SizedBox(width: 8),
                  InsightsStatusPill.reviewStatus(_reviewStatus),
                ],
              ),
            ),
          ],
        ),
        body: Form(
          key: _formKey,
          onChanged: () => setState(() {}),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      _isNew
                          ? 'Write a wellness guide and publish it straight to the MindMate mobile app.'
                          : 'Update this guide — published edits reflect immediately on the mobile app.',
                      style: const TextStyle(
                        fontSize: 14,
                        color: InsightsAdminColors.bodyMuted,
                      ),
                    ),
                  ),
                  _Section(
                    step: '1',
                    title: 'Article content',
                    children: [
                      TextFormField(
                        key: const Key('insight_editor_title'),
                        controller: _title,
                        decoration: const InputDecoration(
                          labelText: 'Title *',
                          hintText: 'e.g. Managing Exam Week Stress',
                        ),
                        onChanged: _onTitleChanged,
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? 'A title is required.'
                            : null,
                      ),
                      TextFormField(
                        key: const Key('insight_editor_subtitle'),
                        controller: _subtitle,
                        decoration: const InputDecoration(
                          labelText: 'Short summary',
                          hintText:
                              '1–2 sentences previewed on the Insights card',
                        ),
                      ),
                      DropdownButtonFormField<String>(
                        key: const Key('insight_editor_category'),
                        initialValue: _categoryId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                          helperText:
                              'Determines which category tile holds this guide on the app.',
                        ),
                        items: [
                          for (final category in insightSeedCategories)
                            DropdownMenuItem(
                              value: category['id'] as String,
                              child: Text(category['label'] as String),
                            ),
                        ],
                        onChanged: (value) =>
                            setState(() => _categoryId = value!),
                      ),
                      TextFormField(
                        key: const Key('insight_editor_body'),
                        controller: _body,
                        minLines: 4,
                        maxLines: 10,
                        decoration: const InputDecoration(
                          labelText: 'Full guide content',
                          hintText:
                              'Write practical, supportive guidance in plain language.',
                        ),
                      ),
                    ],
                  ),
                  _Section(
                    step: '2',
                    title: 'Source & authorship',
                    children: [
                      _SourceModePicker(
                        selected: _sourceMode,
                        onSelected: _selectSourceMode,
                      ),
                      if (_sourceMode == null)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: InsightsAdminColors.amberBg,
                            borderRadius: InsightsAdminTheme.controlRadius,
                            border: Border.all(
                              color: InsightsAdminColors.amberBorder,
                            ),
                          ),
                          child: const Row(
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 18,
                                color: InsightsAdminColors.amberFg,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Pick "Original PACC / MindMate Guide" for campus-written content, or "External Verified Source" if summarizing an outside guideline.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: InsightsAdminColors.amberFg,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      TextFormField(
                        key: const Key('insight_editor_source_title'),
                        controller: _sourceTitle,
                        decoration: InputDecoration(
                          labelText: _isInstitutionMode
                              ? 'Author or campus office'
                              : 'Source title',
                          helperText: _isInstitutionMode
                              ? 'Shown as the verified author on the app (e.g. PACC Wellness Team)'
                              : 'e.g. WHO — Mental Health at Work',
                        ),
                      ),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final field = TextFormField(
                            key: const Key('insight_editor_source_url'),
                            controller: _sourceUrl,
                            decoration: InputDecoration(
                              labelText: _isInstitutionMode
                                  ? 'Reference link (optional)'
                                  : 'HTTPS source link',
                              hintText: 'https://...',
                            ),
                            validator: (value) =>
                                value != null &&
                                    value.trim().isNotEmpty &&
                                    validInsightSourceUri(value) == null
                                ? 'Use a full https:// link without credentials.'
                                : null,
                          );
                          final button = OutlinedButton.icon(
                            style: InsightsAdminTheme.secondaryActionStyle(
                              minHeight: 48,
                            ),
                            onPressed: _testLink,
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 16,
                            ),
                            label: const Text('Test link'),
                          );
                          if (constraints.maxWidth >= 420) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: field),
                                const SizedBox(width: 10),
                                button,
                              ],
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              field,
                              const SizedBox(height: 10),
                              button,
                            ],
                          );
                        },
                      ),
                      if (!_isInstitutionMode)
                        _FieldPair(
                          left: DropdownButtonFormField<String?>(
                            initialValue: _evidenceType,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Evidence type',
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: null,
                                child: Text('Not set'),
                              ),
                              for (final entry
                                  in insightEligibleEvidenceTypes.entries)
                                DropdownMenuItem(
                                  value: entry.key,
                                  child: Text(entry.value),
                                ),
                            ],
                            onChanged: (value) =>
                                setState(() => _evidenceType = value),
                          ),
                          right: DropdownButtonFormField<String?>(
                            initialValue: _rightsStatus,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Usage rights',
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: null,
                                child: Text('Not cleared'),
                              ),
                              for (final entry in _rightsLabels.entries)
                                DropdownMenuItem(
                                  value: entry.key,
                                  child: Text(entry.value),
                                ),
                            ],
                            onChanged: (value) =>
                                setState(() => _rightsStatus = value),
                          ),
                        ),
                      _EligibilityChecklist(
                        gaps: gaps,
                        isInstitutionOriginal: _isInstitutionMode,
                        hasUrl: _sourceUrl.text.trim().isNotEmpty,
                      ),
                    ],
                  ),
                  _Section(
                    step: '3',
                    title: 'Audience & app placement',
                    children: [
                      const Text(
                        'Who can see this guide?',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: InsightsAdminColors.navy,
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final entry in insightTargetRoleLabels.entries)
                            FilterChip(
                              label: Text(entry.value),
                              selected: _roles.contains(entry.key),
                              side: BorderSide(
                                color: _roles.contains(entry.key)
                                    ? InsightsAdminColors.primaryBlue
                                    : InsightsAdminColors.controlBorder,
                              ),
                              onSelected: (value) =>
                                  _toggleRole(entry.key, value),
                            ),
                        ],
                      ),
                      _FieldPair(
                        left: DropdownButtonFormField<String>(
                          initialValue: _sectionId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Home section',
                            helperText:
                                'Published guides also appear automatically in "The latest" and their Category.',
                          ),
                          items: [
                            for (final entry in _sections.entries)
                              DropdownMenuItem(
                                value: entry.key,
                                child: Text(entry.value),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => _sectionId = value!),
                        ),
                        right: DropdownButtonFormField<String?>(
                          initialValue: _actionRoute,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'In-app next step (optional)',
                            helperText:
                                'Adds a helpful action button below the article.',
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: null,
                              child: Text('None'),
                            ),
                            for (final entry
                                in insightActionRouteLabels.entries)
                              DropdownMenuItem(
                                value: entry.key,
                                child: Text(entry.value),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => _actionRoute = value),
                        ),
                      ),
                      if (!_isNew)
                        Material(
                          color: InsightsAdminColors.canvas,
                          shape: const RoundedRectangleBorder(
                            borderRadius: InsightsAdminTheme.controlRadius,
                            side: BorderSide(
                              color: InsightsAdminColors.controlBorder,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: SwitchListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 4,
                            ),
                            title: const Text(
                              'Visible in the mobile app',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: InsightsAdminColors.navy,
                              ),
                            ),
                            subtitle: const Text(
                              'Turn off to temporarily hide this guide without deleting it.',
                              style: TextStyle(
                                fontSize: 12,
                                color: InsightsAdminColors.subtleMuted,
                              ),
                            ),
                            value: _isActive,
                            onChanged: (value) =>
                                setState(() => _isActive = value),
                          ),
                        ),
                    ],
                  ),
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: InsightsAdminTheme.cardDecoration,
                    clipBehavior: Clip.antiAlias,
                    child: Material(
                      type: MaterialType.transparency,
                      child: Theme(
                        data: Theme.of(
                          context,
                        ).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          key: const Key('insight_editor_advanced'),
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 6,
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            20,
                            0,
                            20,
                            20,
                          ),
                          title: const Text(
                            'Advanced options',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: InsightsAdminColors.navy,
                            ),
                          ),
                          subtitle: const Text(
                            'Optional tags, assessment topic matching, display order, and ID',
                            style: TextStyle(
                              fontSize: 12,
                              color: InsightsAdminColors.subtleMuted,
                            ),
                          ),
                          children: [
                            const SizedBox(height: 8),
                            TextFormField(
                              key: const Key('insight_editor_tags'),
                              controller: _tags,
                              decoration: const InputDecoration(
                                labelText:
                                    'Search keywords / tags (comma-separated)',
                                hintText: 'e.g. exams, stress, breathing',
                              ),
                            ),
                            const SizedBox(height: 14),
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Match with assessment focus areas (optional)',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: InsightsAdminColors.navy,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final domain in insightDomainIds)
                                    FilterChip(
                                      label: Text(insightDomainLabel(domain)),
                                      selected: _domains.contains(domain),
                                      side: BorderSide(
                                        color: _domains.contains(domain)
                                            ? InsightsAdminColors.primaryBlue
                                            : InsightsAdminColors.controlBorder,
                                      ),
                                      onSelected: (value) => setState(
                                        () => value
                                            ? _domains.add(domain)
                                            : _domains.remove(domain),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            _FieldPair(
                              left: TextFormField(
                                controller: _categoryLabel,
                                decoration: const InputDecoration(
                                  labelText: 'Card badge override (optional)',
                                  hintText: 'Defaults to Category name',
                                ),
                              ),
                              right: TextFormField(
                                controller: _sortOrder,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Display order',
                                  helperText: 'Lower numbers appear first',
                                ),
                                validator: (value) =>
                                    int.tryParse(value?.trim() ?? '') == null
                                    ? 'Enter a whole number.'
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              key: const Key('insight_editor_id'),
                              controller: _id,
                              readOnly: !_isNew,
                              decoration: InputDecoration(
                                labelText: 'Document ID (auto-generated)',
                                helperText:
                                    'Lowercase letters, numbers, underscores',
                                fillColor: _isNew
                                    ? InsightsAdminColors.surface
                                    : InsightsAdminColors.canvas,
                              ),
                              onChanged: (_) => _idEdited = true,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_error != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: InsightsAdminColors.dangerBg,
                        borderRadius: InsightsAdminTheme.controlRadius,
                        border: Border.all(
                          color: InsightsAdminColors.dangerBorder,
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            size: 18,
                            color: InsightsAdminColors.dangerFg,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _error!,
                              key: const Key('insight_editor_error'),
                              style: const TextStyle(
                                color: InsightsAdminColors.dangerFg,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: InsightsAdminTheme.cardDecoration,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        OutlinedButton(
                          key: const Key('insight_editor_cancel'),
                          style: InsightsAdminTheme.secondaryActionStyle(),
                          onPressed: _saving
                              ? null
                              : () => Navigator.of(context).pop(false),
                          child: const Text('Cancel'),
                        ),
                        OutlinedButton.icon(
                          key: const Key('insight_editor_save_draft'),
                          style: InsightsAdminTheme.secondaryActionStyle(),
                          onPressed: _saving
                              ? null
                              : () => _save(publish: false),
                          icon: _saving && _savingDraft
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.save_outlined, size: 16),
                          label: Text(
                            _saving && _savingDraft
                                ? 'Saving draft…'
                                : 'Save as draft',
                          ),
                        ),
                        FilledButton.icon(
                          key: const Key('insight_editor_save'),
                          style: InsightsAdminTheme.primaryActionStyle,
                          onPressed: _saving
                              ? null
                              : () => _save(publish: true),
                          icon: _saving && !_savingDraft
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.publish_rounded, size: 16),
                          label: Text(
                            _saving && !_savingDraft
                                ? 'Publishing…'
                                : (readyToPublish
                                      ? 'Save & publish'
                                      : 'Publish'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SourceModePicker extends StatelessWidget {
  const _SourceModePicker({required this.selected, required this.onSelected});

  final _InsightSourceMode? selected;
  final ValueChanged<_InsightSourceMode> onSelected;

  @override
  Widget build(BuildContext context) {
    Widget option({
      required Key key,
      required _InsightSourceMode mode,
      required IconData icon,
      required String title,
      required String description,
    }) {
      final isSelected = selected == mode;
      return InkWell(
        key: key,
        onTap: () => onSelected(mode),
        borderRadius: InsightsAdminTheme.controlRadius,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isSelected
                ? InsightsAdminColors.tagBlueBg.withValues(alpha: 0.45)
                : InsightsAdminColors.canvas,
            borderRadius: InsightsAdminTheme.controlRadius,
            border: Border.all(
              color: isSelected
                  ? InsightsAdminColors.primaryBluePressed
                  : InsightsAdminColors.controlBorder,
              width: isSelected ? 1.6 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isSelected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 20,
                color: isSelected
                    ? InsightsAdminColors.navy
                    : InsightsAdminColors.subtleMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icon, size: 15, color: InsightsAdminColors.navy),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: InsightsAdminColors.navy,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: const TextStyle(
                        fontSize: 12,
                        color: InsightsAdminColors.bodyMuted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return _FieldPair(
      left: option(
        key: const Key('source_mode_institution'),
        mode: _InsightSourceMode.institutionOriginal,
        icon: Icons.verified_user_outlined,
        title: 'Original PACC / MindMate Guide',
        description: 'Written by PACC / campus staff. External link optional.',
      ),
      right: option(
        key: const Key('source_mode_external'),
        mode: _InsightSourceMode.externalSource,
        icon: Icons.public_rounded,
        title: 'External Verified Source',
        description:
            'Summarizes an outside guideline or study (WHO, NIMH, CDC, NIH).',
      ),
    );
  }
}

class _FieldPair extends StatelessWidget {
  const _FieldPair({required this.left, required this.right});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth >= 560) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: 14),
            Expanded(child: right),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [left, const SizedBox(height: 14), right],
      );
    },
  );
}

class _Section extends StatelessWidget {
  const _Section({
    required this.step,
    required this.title,
    required this.children,
  });

  final String step;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(20),
    decoration: InsightsAdminTheme.cardDecoration,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: const BoxDecoration(
                color: InsightsAdminColors.tagBlueBg,
                borderRadius: InsightsAdminTheme.tagRadius,
              ),
              child: Text(
                step,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: InsightsAdminColors.navy,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: InsightsAdminColors.navy,
                ),
              ),
            ),
          ],
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 14),
          child: SizedBox(
            height: 2,
            width: double.infinity,
            child: ColoredBox(color: InsightsAdminColors.canvas),
          ),
        ),
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          children[i],
        ],
      ],
    ),
  );
}

class _EligibilityChecklist extends StatelessWidget {
  const _EligibilityChecklist({
    required this.gaps,
    required this.isInstitutionOriginal,
    required this.hasUrl,
  });

  final List<String> gaps;
  final bool isInstitutionOriginal;
  final bool hasUrl;

  @override
  Widget build(BuildContext context) {
    final ready = gaps.isEmpty;
    final checks = <String, bool>{
      (isInstitutionOriginal ? 'Author or campus office' : 'Source title'):
          !gaps.contains('Source title'),
      if (!isInstitutionOriginal || hasUrl)
        'HTTPS source link': !gaps.contains('HTTPS source link'),
      if (!isInstitutionOriginal) ...{
        'Eligible evidence type': !gaps.contains('Eligible evidence type'),
        'Cleared usage rights': !gaps.contains('Cleared rights status'),
      },
    };
    return Container(
      key: const Key('insight_eligibility_checklist'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: InsightsAdminColors.canvas,
        borderRadius: InsightsAdminTheme.controlRadius,
        border: Border.all(color: InsightsAdminColors.controlBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                const Text(
                  'Publishing readiness',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: InsightsAdminColors.navy,
                  ),
                ),
                InsightsStatusPill(
                  label: ready ? 'Ready to publish' : 'Source info needed',
                  background: ready
                      ? InsightsAdminColors.activeBg
                      : InsightsAdminColors.amberBg,
                  foreground: ready
                      ? InsightsAdminColors.activeFg
                      : InsightsAdminColors.amberFg,
                  borderColor: ready
                      ? InsightsAdminColors.activeBorder
                      : InsightsAdminColors.amberBorder,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          for (final entry in checks.entries)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Icon(
                    entry.value
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 18,
                    color: entry.value
                        ? InsightsAdminColors.activeFg
                        : InsightsAdminColors.disabledFg,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      entry.key,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: entry.value
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: entry.value
                            ? InsightsAdminColors.navy
                            : InsightsAdminColors.bodyMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

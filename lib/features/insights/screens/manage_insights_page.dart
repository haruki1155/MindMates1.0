import 'package:flutter/material.dart';

import '../data/admin_insight_catalog_repository.dart';
import '../models/insights_models.dart';
import '../theme/insights_admin_theme.dart';
import '../widgets/insight_content_editor.dart';

/// Admin-only curation of mobile Insights content (`insight_content`).
class ManageInsightsPage extends StatefulWidget {
  const ManageInsightsPage({super.key, this.repository});

  final AdminInsightCatalogRepository? repository;

  @override
  State<ManageInsightsPage> createState() => _ManageInsightsPageState();
}

class _ManageInsightsPageState extends State<ManageInsightsPage> {
  late final _repository = widget.repository ?? AdminInsightCatalogRepository();
  final List<InsightCardItem> _items = [];
  final Set<String> _busyIds = {};
  String? _status;
  String? _role;
  String _query = '';
  bool _loading = true;
  bool _bulkBusy = false;
  String? _error;

  static const _needsSourceFilter = 'needs_source';

  static const _statusFilters = {
    null: 'All',
    'approved': 'Published',
    'pending_review': 'Pending',
    _needsSourceFilter: 'Needs source',
    'draft': 'Draft',
    'archived': 'Archived',
  };

  static const _roleFilters = {
    null: 'All roles',
    'student': 'Student',
    'teaching': 'Teaching',
    'nonTeaching': 'Non-Teaching',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await _repository.loadAllContent();
      if (!mounted) return;
      setState(
        () => _items
          ..clear()
          ..addAll(items),
      );
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to load insights.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static String _statusOf(InsightCardItem item) => item.reviewStatus ?? 'draft';

  static bool _needsSource(InsightCardItem item) =>
      _statusOf(item) != 'archived' && item.provenanceGaps.isNotEmpty;

  List<InsightCardItem> get _visible {
    final query = _query.trim().toLowerCase();
    return _items
        .where((item) {
          if (_status == null) return true;
          if (_status == _needsSourceFilter) return _needsSource(item);
          return _statusOf(item) == _status;
        })
        .where(
          (item) =>
              _role == null ||
              item.targetRoles.contains(_role) ||
              item.targetRoles.contains('all'),
        )
        .where(
          (item) =>
              query.isEmpty ||
              '${item.id} ${item.title} ${item.subtitle} ${item.category} ${item.sourceTitle ?? ''}'
                  .toLowerCase()
                  .contains(query),
        )
        .toList(growable: false);
  }

  Future<void> _edit([InsightCardItem? item]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            InsightContentEditor(repository: _repository, item: item),
      ),
    );
    if (saved == true && mounted) {
      await _load();
      _toast(
        item == null
            ? 'Insight saved — published guides appear immediately on the app.'
            : 'Insight updated.',
      );
    }
  }

  Future<void> _runForItem(
    String itemId,
    Future<void> Function() action, {
    String? successMessage,
  }) async {
    if (_busyIds.contains(itemId)) return;
    setState(() => _busyIds.add(itemId));
    try {
      await action();
      if (mounted) {
        await _load();
        if (successMessage != null) _toast(successMessage);
      }
    } on InsightCatalogValidationException catch (error) {
      _toast(error.message);
    } catch (_) {
      _toast('Unable to update. Check access and retry.');
    } finally {
      if (mounted) setState(() => _busyIds.remove(itemId));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _setStatus(
    InsightCardItem item,
    String status, {
    required String successMessage,
  }) => _runForItem(
    item.id,
    () => _repository.setReviewStatus(
      item: item,
      reviewStatus: status,
      reviewerUid: _repository.currentUid ?? '',
    ),
    successMessage: successMessage,
  );

  Future<void> _confirmDelete(InsightCardItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete insight permanently?'),
        content: Text(
          '"${item.title}" will be permanently removed from the catalog and the mobile app. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_delete_insight_button'),
            style: FilledButton.styleFrom(
              backgroundColor: InsightsAdminColors.dangerFg,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runForItem(
      item.id,
      () => _repository.deleteContent(item.id),
      successMessage: 'Insight deleted.',
    );
  }

  Future<void> _syncBuiltInSources(int count) async {
    if (_bulkBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sync built-in verified sources?'),
        content: Text(
          'This will automatically fill verified WHO, NIMH, CDC, NIH, and PACC source citations on $count built-in library ${count == 1 ? 'guide' : 'guides'} missing source info. Your custom titles and guide text will not be overwritten.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_sync_sources_button'),
            style: InsightsAdminTheme.primaryActionStyle,
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sync sources'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _bulkBusy = true);
    try {
      final synced = await _repository.syncBuiltInVerifiedSources(
        existingItems: _items,
        reviewerUid: _repository.currentUid ?? '',
      );
      if (mounted) {
        await _load();
        _toast(
          synced > 0
              ? 'Synced verified sources for $synced built-in ${synced == 1 ? 'guide' : 'guides'}.'
              : 'All built-in guides already have verified sources.',
        );
      }
    } catch (_) {
      _toast('Unable to sync built-in sources. Check access and retry.');
    } finally {
      if (mounted) setState(() => _bulkBusy = false);
    }
  }

  Future<void> _archiveAllNeedingSource() async {
    if (_bulkBusy) return;
    final targets = _items.where(_needsSource).toList(growable: false);
    if (targets.isEmpty) {
      _toast('No insights currently need source info.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Archive incomplete insights?'),
        content: Text(
          'Archive ${targets.length} ${targets.length == 1 ? 'guide' : 'guides'} missing source info? They will be hidden from the mobile app and can be restored anytime from the Archived tab.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_bulk_archive_button'),
            style: FilledButton.styleFrom(
              backgroundColor: InsightsAdminColors.dangerFg,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Archive all'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _bulkBusy = true);
    try {
      final archived = await _repository.bulkArchive(targets);
      if (mounted) {
        await _load();
        _toast(
          'Archived $archived ${archived == 1 ? 'guide' : 'guides'}. You can restore them from the Archived filter.',
        );
      }
    } catch (_) {
      _toast('Unable to archive items. Check access and retry.');
    } finally {
      if (mounted) setState(() => _bulkBusy = false);
    }
  }

  Widget _buildCard(InsightCardItem item, {required bool compactActions}) {
    final isBusy = _busyIds.contains(item.id) || _bulkBusy;
    final isArchived = _statusOf(item) == 'archived';
    return _InsightRow(
      item: item,
      busy: isBusy,
      compactActions: compactActions,
      onEdit: () => _edit(item),
      onApprove: item.provenanceGaps.isEmpty
          ? () => _setStatus(
              item,
              'approved',
              successMessage: 'Published — now live on the mobile app.',
            )
          : null,
      onToggleActive: () => _runForItem(
        item.id,
        () => _repository.setActive(id: item.id, isActive: !item.isActive),
        successMessage: item.isActive
            ? 'Hidden from the mobile app.'
            : 'Now live on the mobile app.',
      ),
      onArchive: isArchived
          ? () => _setStatus(
              item,
              'pending_review',
              successMessage: 'Insight restored to Pending review.',
            )
          : () => _setStatus(
              item,
              'archived',
              successMessage: 'Insight archived and hidden from the app.',
            ),
      onDelete: () => _confirmDelete(item),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final published = _items.where((item) => item.hasApprovedProvenance).length;
    final needsSourceCount = _items.where(_needsSource).length;
    final pendingCount = _items
        .where(
          (item) =>
              _statusOf(item) != 'archived' &&
              !item.hasApprovedProvenance &&
              item.provenanceGaps.isEmpty,
        )
        .length;
    final syncableCount = _repository.countSyncableBuiltInSources(_items);
    final summaryText =
        '$published Published • $pendingCount Pending • $needsSourceCount Need source info';

    return Theme(
      data: InsightsAdminTheme.data,
      child: ColoredBox(
        key: const Key('insights_page_canvas'),
        color: InsightsAdminColors.canvas,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wideHeader = constraints.maxWidth >= 660;
                    const titleBlock = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Insights Content',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: InsightsAdminColors.navy,
                            letterSpacing: -0.5,
                            height: 1.15,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Publish and organize wellness guides for the MindMate mobile app',
                          style: TextStyle(
                            fontSize: 14,
                            color: InsightsAdminColors.bodyMuted,
                          ),
                        ),
                      ],
                    );

                    final actionColumn = Column(
                      crossAxisAlignment: wideHeader
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Tooltip(
                              message: 'Reload catalog',
                              child: IconButton(
                                key: const Key('refresh_insights_button'),
                                onPressed: _loading || _bulkBusy ? null : _load,
                                icon: const Icon(Icons.refresh_rounded),
                                style: IconButton.styleFrom(
                                  backgroundColor: InsightsAdminColors.surface,
                                  side: const BorderSide(
                                    color: InsightsAdminColors.controlBorder,
                                  ),
                                  shape: const RoundedRectangleBorder(
                                    borderRadius:
                                        InsightsAdminTheme.controlRadius,
                                  ),
                                ),
                              ),
                            ),
                            if (syncableCount > 0 || needsSourceCount > 0)
                              PopupMenuButton<String>(
                                key: const Key('insights_bulk_menu'),
                                enabled: !_bulkBusy,
                                tooltip: 'Catalog cleanup tools',
                                onSelected: (choice) {
                                  if (choice == 'sync') {
                                    _syncBuiltInSources(syncableCount);
                                  } else if (choice == 'archive_incomplete') {
                                    _archiveAllNeedingSource();
                                  }
                                },
                                itemBuilder: (_) => [
                                  if (syncableCount > 0)
                                    PopupMenuItem(
                                      value: 'sync',
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.auto_fix_high_rounded,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              'Sync built-in sources ($syncableCount)',
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (needsSourceCount > 0)
                                    PopupMenuItem(
                                      value: 'archive_incomplete',
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.archive_outlined,
                                            size: 18,
                                            color: InsightsAdminColors.dangerFg,
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              'Archive incomplete ($needsSourceCount)',
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                                child: Container(
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  decoration:
                                      InsightsAdminTheme.controlDecoration,
                                  child: const Icon(
                                    Icons.more_vert_rounded,
                                    color: InsightsAdminColors.navy,
                                    size: 20,
                                  ),
                                ),
                              ),
                            FilledButton.icon(
                              key: const Key('new_insight_button'),
                              style: InsightsAdminTheme.newInsightButtonStyle,
                              onPressed: _bulkBusy ? null : () => _edit(),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('New insight'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          key: const Key('insights_summary_banner'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: const BoxDecoration(
                            color: InsightsAdminColors.summaryPillBg,
                            borderRadius: InsightsAdminTheme.pillRadius,
                          ),
                          child: Text(
                            summaryText,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: InsightsAdminColors.navy,
                            ),
                          ),
                        ),
                      ],
                    );

                    if (wideHeader) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Expanded(child: titleBlock),
                          const SizedBox(width: 20),
                          actionColumn,
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        titleBlock,
                        const SizedBox(height: 14),
                        actionColumn,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 20),
                _InsightsFilterBar(
                  statusFilters: _statusFilters,
                  selectedStatus: _status,
                  onStatusChanged: (value) => setState(() => _status = value),
                  roleFilters: _roleFilters,
                  selectedRole: _role,
                  onRoleChanged: (value) => setState(() => _role = value),
                  onQueryChanged: (value) => setState(() => _query = value),
                ),
                if (!_loading && syncableCount > 0) ...[
                  const SizedBox(height: 14),
                  _SyncSourcesBanner(
                    count: syncableCount,
                    busy: _bulkBusy,
                    onSync: () => _syncBuiltInSources(syncableCount),
                  ),
                ],
                const SizedBox(height: 18),
                if (_error != null)
                  Container(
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
                            style: const TextStyle(
                              color: InsightsAdminColors.dangerFg,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (visible.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 32,
                    ),
                    decoration: InsightsAdminTheme.cardDecoration,
                    child: const Center(
                      child: Text(
                        'No insights match these filters.',
                        style: TextStyle(
                          fontSize: 14,
                          color: InsightsAdminColors.bodyMuted,
                        ),
                      ),
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final twoColumns = constraints.maxWidth >= 820;
                      const columnGap = 16.0;
                      final cardInnerWidth =
                          (twoColumns
                              ? (constraints.maxWidth - columnGap) / 2
                              : constraints.maxWidth) -
                          40;
                      final compactActions = cardInnerWidth < 330;

                      if (!twoColumns) {
                        return Column(
                          key: const Key('insights_card_grid_single'),
                          children: [
                            for (var i = 0; i < visible.length; i++) ...[
                              if (i > 0) const SizedBox(height: 16),
                              _buildCard(
                                visible[i],
                                compactActions: compactActions,
                              ),
                            ],
                          ],
                        );
                      }

                      return Column(
                        key: const Key('insights_card_grid_two_col'),
                        children: [
                          for (var i = 0; i < visible.length; i += 2) ...[
                            if (i > 0) const SizedBox(height: 16),
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _buildCard(
                                      visible[i],
                                      compactActions: compactActions,
                                    ),
                                  ),
                                  const SizedBox(width: columnGap),
                                  Expanded(
                                    child: i + 1 < visible.length
                                        ? _buildCard(
                                            visible[i + 1],
                                            compactActions: compactActions,
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SyncSourcesBanner extends StatelessWidget {
  const _SyncSourcesBanner({
    required this.count,
    required this.busy,
    required this.onSync,
  });

  final int count;
  final bool busy;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('insights_sync_sources_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: InsightsAdminColors.surface,
        borderRadius: InsightsAdminTheme.cardRadius,
        border: Border.all(color: InsightsAdminColors.primaryBlue, width: 1.2),
        boxShadow: InsightsAdminTheme.cardShadow,
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  color: InsightsAdminColors.tagBlueBg,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.auto_fix_high_rounded,
                  size: 18,
                  color: InsightsAdminColors.navy,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$count built-in library ${count == 1 ? 'guide is' : 'guides are'} missing verified source info',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: InsightsAdminColors.navy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Fill verified WHO, NIMH, CDC, NIH, and PACC citations in one click.',
                      style: TextStyle(
                        fontSize: 12,
                        color: InsightsAdminColors.bodyMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          FilledButton.icon(
            key: const Key('sync_builtin_sources_button'),
            style: InsightsAdminTheme.primaryActionStyle,
            onPressed: busy ? null : onSync,
            icon: busy
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.verified_outlined, size: 16),
            label: Text(busy ? 'Syncing…' : 'Sync built-in sources'),
          ),
        ],
      ),
    );
  }
}

class _InsightsFilterBar extends StatelessWidget {
  const _InsightsFilterBar({
    required this.statusFilters,
    required this.selectedStatus,
    required this.onStatusChanged,
    required this.roleFilters,
    required this.selectedRole,
    required this.onRoleChanged,
    required this.onQueryChanged,
  });

  final Map<String?, String> statusFilters;
  final String? selectedStatus;
  final ValueChanged<String?> onStatusChanged;
  final Map<String?, String> roleFilters;
  final String? selectedRole;
  final ValueChanged<String?> onRoleChanged;
  final ValueChanged<String> onQueryChanged;

  @override
  Widget build(BuildContext context) {
    final roleDropdown = Container(
      key: const Key('insights_role_filter'),
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: InsightsAdminTheme.controlDecoration,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: selectedRole,
          isDense: true,
          borderRadius: InsightsAdminTheme.controlRadius,
          dropdownColor: InsightsAdminColors.surface,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 20,
            color: InsightsAdminColors.bodyMuted,
          ),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: InsightsAdminColors.navy,
          ),
          items: [
            for (final entry in roleFilters.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: onRoleChanged,
        ),
      ),
    );

    final searchField = SizedBox(
      height: 42,
      child: TextField(
        key: const Key('insights_search_field'),
        style: const TextStyle(
          fontSize: 13.5,
          color: InsightsAdminColors.navy,
        ),
        decoration: const InputDecoration(
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 19,
            color: InsightsAdminColors.subtleMuted,
          ),
          hintText: 'Search insights',
          contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        ),
        onChanged: onQueryChanged,
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final compactSegment = constraints.maxWidth < 520;
        final segmentedControl = _StatusSegmentedControl(
          filters: statusFilters,
          selected: selectedStatus,
          onSelected: onStatusChanged,
          pillContainer: !compactSegment,
        );

        if (constraints.maxWidth >= 960) {
          return Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(child: segmentedControl),
                    const SizedBox(width: 12),
                    roleDropdown,
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(width: 220, child: searchField),
            ],
          );
        }
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            segmentedControl,
            roleDropdown,
            SizedBox(
              width: constraints.maxWidth < 360 ? constraints.maxWidth : 230,
              child: searchField,
            ),
          ],
        );
      },
    );
  }
}

class _StatusSegmentedControl extends StatelessWidget {
  const _StatusSegmentedControl({
    required this.filters,
    required this.selected,
    required this.onSelected,
    required this.pillContainer,
  });

  final Map<String?, String> filters;
  final String? selected;
  final ValueChanged<String?> onSelected;
  final bool pillContainer;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('insights_status_segmented_control'),
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: InsightsAdminColors.surface,
      borderRadius: pillContainer
          ? InsightsAdminTheme.pillRadius
          : InsightsAdminTheme.controlRadius,
      border: Border.all(color: InsightsAdminColors.controlBorder, width: 1),
    ),
    child: Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final entry in filters.entries)
          _SegmentButton(
            key: Key('status_filter_${entry.key ?? 'all'}'),
            label: entry.value,
            selected: selected == entry.key,
            onPressed: () => onSelected(entry.key),
          ),
      ],
    ),
  );
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? InsightsAdminColors.ctaYellow : Colors.transparent,
    borderRadius: InsightsAdminTheme.pillRadius,
    child: InkWell(
      onTap: onPressed,
      borderRadius: InsightsAdminTheme.pillRadius,
      hoverColor: selected
          ? InsightsAdminColors.ctaYellowHover
          : InsightsAdminColors.canvas,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              const Icon(
                Icons.check_rounded,
                size: 14,
                color: InsightsAdminColors.navy,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: InsightsAdminColors.navy,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _InsightRow extends StatelessWidget {
  const _InsightRow({
    required this.item,
    required this.busy,
    required this.compactActions,
    required this.onEdit,
    required this.onApprove,
    required this.onToggleActive,
    required this.onArchive,
    required this.onDelete,
  });

  final InsightCardItem item;
  final bool busy;
  final bool compactActions;
  final VoidCallback onEdit;
  final VoidCallback? onApprove;
  final VoidCallback onToggleActive;
  final VoidCallback onArchive;
  final VoidCallback onDelete;

  String get _description {
    final subtitle = item.subtitle.trim();
    if (subtitle.isNotEmpty) return subtitle;
    return item.body?.trim() ?? '';
  }

  Widget _actionLabel(IconData icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(icon, size: 15),
      const SizedBox(width: 5),
      Flexible(
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final eligible = item.hasApprovedProvenance;
    final status = item.reviewStatus ?? 'draft';
    final isArchived = status == 'archived';
    final description = _description;
    final showApprove = status != 'approved' && !isArchived;
    final needsSource = !isArchived && !eligible && item.provenanceGaps.isNotEmpty;

    final categoryTags = <Widget>[
      for (final role in item.targetRoles)
        InsightsCategoryTag(insightTargetRoleLabels[role] ?? role),
      for (final domain in item.domainIds)
        InsightsCategoryTag(insightDomainLabel(domain)),
      if (item.domainIds.isEmpty && item.category.trim().isNotEmpty)
        InsightsCategoryTag(item.category),
      InsightsCategoryTag(
        eligible ? 'Featured ready' : 'Library',
        icon: eligible ? Icons.verified_outlined : null,
        muted: !eligible,
        highlighted: eligible,
      ),
    ];

    final actions = <(int, Widget)>[
      (
        10,
        OutlinedButton(
          key: Key('edit_${item.id}'),
          style: InsightsAdminTheme.secondaryActionStyle(),
          onPressed: busy ? null : onEdit,
          child: _actionLabel(Icons.edit_outlined, 'Edit'),
        ),
      ),
      if (showApprove)
        (
          13,
          Tooltip(
            message: onApprove == null
                ? 'Tap Edit to add source info or mark as a PACC / MindMate guide'
                : 'Publish live & enable for Featured card',
            child: FilledButton(
              key: Key('approve_${item.id}'),
              style: InsightsAdminTheme.primaryActionStyle,
              onPressed: busy ? null : onApprove,
              child: _actionLabel(Icons.check_rounded, 'Publish'),
            ),
          ),
        ),
      (
        10,
        OutlinedButton(
          key: Key('toggle_active_${item.id}'),
          style: InsightsAdminTheme.secondaryActionStyle(),
          onPressed: busy ? null : onToggleActive,
          child: _actionLabel(
            item.isActive
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
            item.isActive ? 'Hide' : 'Show',
          ),
        ),
      ),
      (
        12,
        OutlinedButton(
          key: Key('archive_${item.id}'),
          style: InsightsAdminTheme.secondaryActionStyle(
            destructiveHover: !isArchived,
          ),
          onPressed: busy ? null : onArchive,
          child: _actionLabel(
            isArchived ? Icons.unarchive_outlined : Icons.archive_outlined,
            isArchived ? 'Restore' : 'Archive',
          ),
        ),
      ),
    ];

    final isCampusGuideWithoutUrl =
        item.isInstitutionOriginal && item.validSourceUri == null;

    return Container(
      key: Key('insight_row_${item.id}'),
      padding: const EdgeInsets.all(20),
      decoration: InsightsAdminTheme.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      item.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: InsightsAdminColors.navy,
                        height: 1.25,
                      ),
                    ),
                  ),
                  if (needsSource) ...[
                    const SizedBox(width: 8),
                    InsightsStatusPill.needsSourceInfo(
                      key: Key('needs_provenance_${item.id}'),
                    ),
                  ],
                  const SizedBox(width: 4),
                  SizedBox(
                    width: 30,
                    height: 30,
                    child: PopupMenuButton<String>(
                      key: Key('more_actions_${item.id}'),
                      enabled: !busy,
                      padding: EdgeInsets.zero,
                      tooltip: 'More options',
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        size: 18,
                        color: InsightsAdminColors.subtleMuted,
                      ),
                      onSelected: (choice) {
                        if (choice == 'delete') onDelete();
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          key: Key('delete_${item.id}'),
                          value: 'delete',
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: InsightsAdminColors.dangerFg,
                              ),
                              SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Delete',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: InsightsAdminColors.dangerFg,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  InsightsStatusPill.active(item.isActive),
                  InsightsStatusPill.reviewStatus(status),
                  if (busy)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: categoryTags),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: InsightsAdminColors.bodyText,
                    height: 1.42,
                  ),
                ),
              ],
              if (isCampusGuideWithoutUrl) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.verified_user_outlined,
                      size: 13,
                      color: InsightsAdminColors.activeFg,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        '${item.sourceTitle ?? 'PACC Wellness Team'} • Original campus guide',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: InsightsAdminColors.subtleMuted,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ] else if (item.sourceTitle != null || item.sourceUrl != null) ...[
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.link_rounded,
                        size: 13,
                        color: InsightsAdminColors.subtleMuted,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        item.sourceUrl != null
                            ? '${item.sourceTitle ?? 'Untitled source'} — ${item.sourceUrl}'
                            : item.sourceTitle ?? 'Untitled source',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: InsightsAdminColors.subtleMuted,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (needsSource) ...[
                const SizedBox(height: 6),
                Text(
                  'Missing: ${item.provenanceGaps.join(', ')} — tap Edit to add a source or mark as an original PACC / MindMate guide.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: InsightsAdminColors.bodyMuted,
                    height: 1.35,
                  ),
                ),
              ],
            ],
          ),
          Column(
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 14, bottom: 12),
                child: SizedBox(
                  height: 2,
                  width: double.infinity,
                  child: ColoredBox(color: InsightsAdminColors.canvas),
                ),
              ),
              if (!compactActions)
                Row(
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(flex: actions[i].$1, child: actions[i].$2),
                    ],
                  ],
                )
              else
                Column(
                  children: [
                    for (var i = 0; i < actions.length; i += 2) ...[
                      if (i > 0) const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: actions[i].$2),
                          if (i + 1 < actions.length) ...[
                            const SizedBox(width: 8),
                            Expanded(child: actions[i + 1].$2),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

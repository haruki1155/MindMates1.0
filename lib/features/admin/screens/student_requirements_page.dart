import 'package:cloud_functions/cloud_functions.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../repositories/student_requirements_repository.dart';
import '../services/admin_file_download.dart';
import '../services/admin_import_file_picker.dart';
import '../theme/admin_theme.dart';

typedef RequirementFilePicker = Future<AdminImportFile?> Function();

Future<AdminImportFile?> _pickRequirementFile() =>
    pickAdminImportFile(accept: '.pdf,.jpg,.jpeg,.png');

/// Counselors tick each student's requirements and upload the submitted file
/// (students of their assigned colleges only, enforced on the server). The
/// super administrator also manages the item list and sees completion.
class StudentRequirementsPage extends StatefulWidget {
  const StudentRequirementsPage({
    super.key,
    required this.isSuperAdmin,
    this.repository,
    this.pickFile = _pickRequirementFile,
    this.download = downloadAdminFile,
  });

  final bool isSuperAdmin;
  final StudentRequirementsRepository? repository;
  final RequirementFilePicker pickFile;
  final AdminFileDownloader download;

  @override
  State<StudentRequirementsPage> createState() =>
      _StudentRequirementsPageState();
}

class _StudentRequirementsPageState extends State<StudentRequirementsPage> {
  late final StudentRequirementsRepository _repo =
      widget.repository ?? StudentRequirementsRepository();
  final _search = TextEditingController();
  final _newItem = TextEditingController();
  List<RequirementItem> _items = const [];
  List<RequirementRow> _rows = const [];
  String? _nextPageToken;
  RequirementSummary? _summary;
  bool _loading = true;
  String? _error;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _newItem.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      if (mounted) setState(() => _error = null);
    } catch (e) {
      if (mounted) setState(() => _error = _messageOf(e));
    }
  }

  String _messageOf(Object e) {
    final message = e is FirebaseFunctionsException ? e.message : null;
    return message != null && message.isNotEmpty
        ? message
        : 'Something went wrong. Please try again.';
  }

  Future<void> _load({bool more = false}) => _run(() async {
    setState(() => _loading = true);
    try {
      final page = await _repo.list(
        search: _search.text,
        pageToken: more ? _nextPageToken : null,
      );
      final summary = widget.isSuperAdmin && !more
          ? await _repo.summary()
          : _summary;
      if (!mounted) return;
      setState(() {
        _items = page.items;
        _rows = more ? [..._rows, ...page.rows] : page.rows;
        _nextPageToken = page.nextPageToken;
        _summary = summary;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  });

  void _replaceMark(String studentKey, String itemId, RequirementMark mark) {
    _rows = [
      for (final r in _rows)
        r.studentKey == studentKey
            ? RequirementRow(
                studentKey: r.studentKey,
                studentNo: r.studentNo,
                name: r.name,
                college: r.college,
                marks: {...r.marks, itemId: mark},
                complete: _items.every(
                  (i) =>
                      i.id == itemId ? mark.done : r.marks[i.id]?.done == true,
                ),
              )
            : r,
    ];
  }

  Future<void> _withBusy(String key, Future<void> Function() action) async {
    setState(() => _busy.add(key));
    await _run(action);
    if (mounted) setState(() => _busy.remove(key));
  }

  Future<void> _setMark(RequirementRow row, RequirementItem item, bool done) =>
      _withBusy('${row.studentKey}/${item.id}', () async {
        await _repo.setMark(row.studentKey, item.id, done);
        if (!mounted) return;
        setState(
          () => _replaceMark(
            row.studentKey,
            item.id,
            RequirementMark(done: done, fileName: row.marks[item.id]?.fileName),
          ),
        );
      });

  Future<void> _upload(RequirementRow row, RequirementItem item) async {
    final file = await widget.pickFile();
    if (file == null || !mounted) return;
    await _withBusy('${row.studentKey}/${item.id}', () async {
      final name = await _repo.upload(row.studentKey, item.id, file);
      if (!mounted) return;
      setState(
        () => _replaceMark(
          row.studentKey,
          item.id,
          RequirementMark(done: true, fileName: name),
        ),
      );
    });
  }

  Future<void> _download(RequirementRow row, RequirementItem item) =>
      _withBusy('${row.studentKey}/${item.id}', () async {
        final file = await _repo.download(row.studentKey, item.id);
        widget.download(file.fileName, file.bytes, file.contentType);
      });

  Future<void> _saveItems(List<RequirementItem> next) => _run(() async {
    final saved = await _repo.saveItems(next);
    if (!mounted) return;
    setState(() => _items = saved.where((i) => i.active).toList());
    await _load();
  });

  Future<void> _addItem() async {
    final label = _newItem.text.trim();
    if (label.isEmpty) return;
    _newItem.clear();
    await _saveItems([
      ..._items,
      RequirementItem(id: '', label: label, requiresFile: false, active: true),
    ]);
  }

  Future<void> _archive(RequirementItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Archive "${item.label}"?'),
        content: const Text(
          'It leaves the checklist. Marks and files already recorded are '
          'kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Archive'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _saveItems([
      for (final i in _items) i.id == item.id ? i.copyWith(active: false) : i,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Student Requirements',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 16),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _error!,
              style: const TextStyle(color: AdminColors.danger),
            ),
          ),
        if (widget.isSuperAdmin) ...[
          if (_summary != null) _summaryCard(_summary!),
          _itemsCard(),
        ],
        _checklistCard(),
      ],
    );
  }

  Widget _summaryCard(RequirementSummary summary) {
    final percent = summary.activeStudents == 0
        ? 0
        : (summary.completeStudents * 100 / summary.activeStudents).round();
    final maxY = summary.colleges.fold<int>(
      1,
      (m, c) => c.total > m ? c.total : m,
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Completion',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 4),
            Text(
              '${summary.completeStudents} of ${summary.activeStudents} '
              'students completed ($percent%)',
            ),
            const SizedBox(height: 8),
            const Row(
              children: [
                _Legend(color: AdminColors.success, label: 'Completed'),
                SizedBox(width: 16),
                _Legend(color: AdminColors.border, label: 'Active students'),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 240,
              child: BarChart(
                BarChartData(
                  maxY: maxY.toDouble(),
                  gridData: const FlGridData(drawVerticalLine: false),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        getTitlesWidget: (value, meta) {
                          final i = value.toInt();
                          if (i < 0 || i >= summary.colleges.length) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            meta: meta,
                            child: Text(
                              summary.colleges[i].college,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < summary.colleges.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: summary.colleges[i].complete.toDouble(),
                            color: AdminColors.success,
                            width: 14,
                          ),
                          BarChartRodData(
                            toY: summary.colleges[i].total.toDouble(),
                            color: AdminColors.border,
                            width: 14,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemsCard() => Card(
    margin: const EdgeInsets.only(bottom: 16),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Requirement items',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          for (final item in _items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(item.label),
              subtitle: Row(
                children: [
                  Switch(
                    value: item.requiresFile,
                    onChanged: (v) => _saveItems([
                      for (final i in _items)
                        i.id == item.id ? i.copyWith(requiresFile: v) : i,
                    ]),
                  ),
                  const Text('Needs a file'),
                ],
              ),
              trailing: IconButton(
                key: Key('archive-${item.id}'),
                tooltip: 'Archive',
                icon: const Icon(Icons.archive_outlined),
                onPressed: () => _archive(item),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('new-item-label'),
                  controller: _newItem,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'New item'),
                  onSubmitted: (_) => _addItem(),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(onPressed: _addItem, child: const Text('Add item')),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _checklistCard() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  decoration: const InputDecoration(
                    labelText: 'Student No.',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onSubmitted: (_) => _load(),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(onPressed: _load, child: const Text('Search')),
            ],
          ),
          const SizedBox(height: 12),
          if (_items.isEmpty && !_loading)
            const Text('No requirement items yet.')
          else if (_rows.isEmpty && !_loading)
            const Text('No students found.')
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: [
                  const DataColumn(label: Text('Student')),
                  const DataColumn(label: Text('College')),
                  for (final item in _items)
                    DataColumn(label: Text(item.label)),
                  const DataColumn(label: Text('Status')),
                ],
                rows: [
                  for (final row in _rows)
                    DataRow(
                      cells: [
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [Text(row.name), Text(row.studentNo)],
                          ),
                        ),
                        DataCell(Text(row.college)),
                        for (final item in _items) DataCell(_cell(row, item)),
                        DataCell(
                          Text(
                            row.complete ? 'Complete' : 'Incomplete',
                            style: TextStyle(
                              color: row.complete
                                  ? AdminColors.success
                                  : AdminColors.muted,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          if (_loading) const LinearProgressIndicator(),
          if (_nextPageToken != null && !_loading)
            TextButton(
              onPressed: () => _load(more: true),
              child: const Text('Load more'),
            ),
        ],
      ),
    ),
  );

  Widget _cell(RequirementRow row, RequirementItem item) {
    final mark = row.marks[item.id];
    final busy = _busy.contains('${row.studentKey}/${item.id}');
    final id = '${row.studentKey}-${item.id}';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Checkbox(
          key: Key('mark-$id'),
          value: mark?.done == true,
          // A file item is ticked by uploading; unticking stays possible.
          onChanged:
              busy ||
                  (item.requiresFile &&
                      mark?.fileName == null &&
                      mark?.done != true)
              ? null
              : (v) => _setMark(row, item, v == true),
        ),
        if (item.requiresFile)
          IconButton(
            key: Key('upload-$id'),
            tooltip: 'Upload file',
            icon: const Icon(Icons.upload_file),
            onPressed: busy ? null : () => _upload(row, item),
          ),
        if (mark?.fileName != null)
          TextButton(
            key: Key('download-$id'),
            onPressed: busy ? null : () => _download(row, item),
            child: Text(mark!.fileName!),
          ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 12, height: 12, color: color),
      const SizedBox(width: 6),
      Text(label),
    ],
  );
}

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../repositories/student_requirements_repository.dart';
import '../services/admin_file_download.dart';
import '../services/admin_import_file_picker.dart';
import '../theme/admin_theme.dart';

typedef RequirementFilePicker = Future<AdminImportFile?> Function();

Future<AdminImportFile?> _pickRequirementFile() =>
    pickAdminImportFile(accept: '.pdf,.jpg,.jpeg,.png');

String _requirementError(Object e) {
  final message = e is FirebaseFunctionsException ? e.message : null;
  return message != null && message.isNotEmpty
      ? message
      : 'Something went wrong. Please try again.';
}

String _trackLabel(bool transferee) => transferee ? 'Transferee' : 'Regular';

/// Counselors tick each student's enrollment documents and upload the
/// submitted file (students of their assigned colleges only, enforced on the
/// server). The lists are fixed; a student is on the Regular or the
/// Transferee list. The super administrator also sees completion.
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
  List<RequirementItem> _items = const [];
  List<RequirementRow> _rows = const [];
  String? _nextPageToken;
  RequirementSummary? _summary;
  Map<String, String> _colleges = const {};
  String? _collegeId;
  String? _yearLevel;
  bool _sortByName = false;
  bool _loading = true;
  String? _error;
  final _busy = <String>{};
  final _pending = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      if (mounted) setState(() => _error = null);
    } catch (e) {
      if (mounted) setState(() => _error = _requirementError(e));
    }
  }

  Future<void> _load({bool more = false}) => _run(() async {
    setState(() => _loading = true);
    try {
      // The list and the completion summary load in parallel.
      final summaryFuture = widget.isSuperAdmin && !more
          ? _repo.summary()
          : Future.value(_summary);
      summaryFuture.ignore(); // still awaited below; only if list() throws
      final page = await _repo.list(
        search: _search.text,
        pageToken: more ? _nextPageToken : null,
        collegeId: _collegeId,
        yearLevel: _yearLevel,
        sortByName: _sortByName,
      );
      final summary = await summaryFuture;
      if (!mounted) return;
      setState(() {
        _items = page.items;
        _rows = more ? [..._rows, ...page.rows] : page.rows;
        _nextPageToken = page.nextPageToken;
        _summary = summary;
        if (page.colleges != null) _colleges = page.colleges!;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  });

  void _replaceRow(
    String studentKey,
    RequirementRow Function(RequirementRow) change,
  ) {
    _rows = [for (final r in _rows) r.studentKey == studentKey ? change(r) : r];
  }

  RequirementRow _copy(
    RequirementRow r, {
    Map<String, RequirementMark>? marks,
    bool? transferee,
    required bool complete,
  }) => RequirementRow(
    studentKey: r.studentKey,
    studentNo: r.studentNo,
    name: r.name,
    college: r.college,
    marks: marks ?? r.marks,
    complete: complete,
    transferee: transferee ?? r.transferee,
  );

  Future<void> _withBusy(String key, Future<void> Function() action) async {
    setState(() => _busy.add(key));
    await _run(action);
    if (mounted) setState(() => _busy.remove(key));
  }

  void _applyMark(RequirementRow stale, String itemId, RequirementMark mark) {
    // Read the live row: another tick on it may have landed since.
    final row = _live(stale);
    final marks = {...row.marks, itemId: mark};
    final complete = row
        .itemsOf(_items)
        .every((i) => marks[i.id]?.done == true);
    setState(
      () => _replaceRow(
        row.studentKey,
        (r) => _copy(r, marks: marks, complete: complete),
      ),
    );
  }

  /// Ticks at once and saves in the background; a failed save puts the
  /// previous mark back. Taps on an item still saving are ignored.
  Future<void> _setMark(RequirementRow row, RequirementItem item, bool done) {
    final key = '${row.studentKey}/${item.id}';
    if (_pending.contains(key)) return Future.value();
    final previous = row.marks[item.id];
    _pending.add(key);
    _applyMark(
      row,
      item.id,
      RequirementMark(done: done, fileName: previous?.fileName),
    );
    return _run(() async {
      try {
        await _repo.setMark(row.studentKey, item.id, done);
      } catch (_) {
        if (mounted) {
          _applyMark(
            row,
            item.id,
            previous ?? const RequirementMark(done: false),
          );
        }
        rethrow;
      } finally {
        _pending.remove(key);
      }
    });
  }

  RequirementRow _live(RequirementRow stale) => _rows.firstWhere(
    (r) => r.studentKey == stale.studentKey,
    orElse: () => stale,
  );

  void _applyTrack(RequirementRow stale, bool transferee) {
    final row = _copy(_live(stale), transferee: transferee, complete: false);
    final complete = row
        .itemsOf(_items)
        .every((i) => row.marks[i.id]?.done == true);
    setState(
      () => _replaceRow(row.studentKey, (r) => _copy(row, complete: complete)),
    );
  }

  /// Shows the new list at once and saves in the background; a failed save
  /// puts the previous list back. Taps while it saves are ignored.
  Future<void> _setTransferee(RequirementRow row, bool transferee) {
    final key = '${row.studentKey}/track';
    if (_pending.contains(key)) return Future.value();
    _pending.add(key);
    _applyTrack(row, transferee);
    return _run(() async {
      try {
        await _repo.setTransferee(row.studentKey, transferee);
      } catch (_) {
        if (mounted) _applyTrack(row, !transferee);
        rethrow;
      } finally {
        _pending.remove(key);
      }
    });
  }

  /// Clears the item's file; its tick is left as the counselor set it.
  Future<void> _removeFile(RequirementRow row, RequirementItem item) async {
    final fileName = row.marks[item.id]?.fileName ?? 'This file';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove file?'),
        content: Text('$fileName will be removed from "${item.label}".'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _withBusy('${row.studentKey}/${item.id}', () async {
      await _repo.removeFile(row.studentKey, item.id);
      if (!mounted) return;
      final done = _live(row).marks[item.id]?.done == true;
      _applyMark(row, item.id, RequirementMark(done: done));
    });
  }

  Future<void> _upload(RequirementRow row, RequirementItem item) async {
    final file = await widget.pickFile();
    if (file == null || !mounted) return;
    await _withBusy('${row.studentKey}/${item.id}', () async {
      final name = await _repo.upload(row.studentKey, item.id, file);
      if (!mounted) return;
      _applyMark(row, item.id, RequirementMark(done: true, fileName: name));
    });
  }

  Future<void> _download(RequirementRow row, RequirementItem item) =>
      _withBusy('${row.studentKey}/${item.id}', () async {
        final file = await _repo.download(row.studentKey, item.id);
        widget.download(file.fileName, file.bytes, file.contentType);
      });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        Text(
          'Student Requirements',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text(
          'Track the enrollment documents each student has submitted.',
          style: TextStyle(color: AdminColors.muted),
        ),
        const SizedBox(height: 32),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Text(
              _error!,
              style: const TextStyle(color: AdminColors.danger),
            ),
          ),
        if (widget.isSuperAdmin && _summary != null) ...[
          _summaryCard(_summary!),
          const SizedBox(height: 24),
        ],
        if (_items.isNotEmpty) ...[_listsCard(), const SizedBox(height: 24)],
        _studentsCard(),
      ],
    );
  }

  Widget _card({
    required String title,
    String? subtitle,
    required Widget child,
  }) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 8),
            Text(subtitle, style: const TextStyle(color: AdminColors.muted)),
          ],
          const SizedBox(height: 24),
          child,
        ],
      ),
    ),
  );

  Widget _summaryCard(RequirementSummary summary) {
    final percent = summary.activeStudents == 0
        ? 0
        : (summary.completeStudents * 100 / summary.activeStudents).round();
    return _card(
      title: 'Completion',
      subtitle:
          '${summary.completeStudents} of ${summary.activeStudents} '
          'students completed ($percent%)',
      child: Column(
        children: [
          for (final c in summary.colleges)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Text(
                      c.college,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 5,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: c.total == 0 ? 0 : c.complete / c.total,
                        minHeight: 8,
                        color: AdminColors.success,
                        backgroundColor: AdminColors.surfaceMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  SizedBox(
                    width: 64,
                    child: Text(
                      '${c.complete}/${c.total}',
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _listsCard() {
    Widget list(String title, List<RequirementItem> items) => SizedBox(
      width: 400,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('${i + 1}. ${items[i].label}'),
            ),
        ],
      ),
    );
    return _card(
      title: 'Requirements',
      child: Wrap(
        spacing: 32,
        runSpacing: 24,
        children: [
          list('Regular students', [
            for (final i in _items)
              if (i.regular) i,
          ]),
          list('Transferees', [
            for (final i in _items)
              if (i.transferee) i,
          ]),
        ],
      ),
    );
  }

  Widget _filter<T>({
    required Key key,
    required String label,
    required double width,
    required T value,
    required Map<T, String> options,
    required void Function(T) onChanged,
  }) => SizedBox(
    width: width,
    child: DropdownButtonFormField<T>(
      key: key,
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final e in options.entries)
          DropdownMenuItem<T>(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: _loading
          ? null
          : (v) {
              setState(() => onChanged(v as T));
              _load();
            },
    ),
  );

  Widget _studentsCard() => _card(
    title: 'Students',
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
            const SizedBox(width: 16),
            OutlinedButton(onPressed: _load, child: const Text('Search')),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            _filter<String?>(
              key: const Key('filter-college'),
              label: 'College',
              width: 320,
              value: _collegeId,
              options: {null: 'All colleges', ..._colleges},
              onChanged: (v) => _collegeId = v,
            ),
            _filter<String?>(
              key: const Key('filter-year'),
              label: 'Year level',
              width: 180,
              value: _yearLevel,
              options: const {
                null: 'All years',
                '1st Year': '1st Year',
                '2nd Year': '2nd Year',
                '3rd Year': '3rd Year',
                '4th Year': '4th Year',
                '5th Year': '5th Year',
              },
              onChanged: (v) => _yearLevel = v,
            ),
            _filter<bool>(
              key: const Key('filter-sort'),
              label: 'Sort by',
              width: 200,
              value: _sortByName,
              options: const {false: 'Student No.', true: 'Name (A–Z)'},
              onChanged: (v) => _sortByName = v,
            ),
          ],
        ),
        const SizedBox(height: 24),
        if (_rows.isEmpty && !_loading)
          const Text(
            'No students found.',
            style: TextStyle(color: AdminColors.muted),
          ),
        for (final row in _rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _studentTile(row),
          ),
        if (_loading) const LinearProgressIndicator(),
        if (_nextPageToken != null && !_loading)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: TextButton(
              onPressed: () => _load(more: true),
              child: const Text('Load more'),
            ),
          ),
      ],
    ),
  );

  Widget _studentTile(RequirementRow row) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AdminColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ExpansionTile(
        key: PageStorageKey('student-${row.studentKey}'),
        shape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: Text(
          row.name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${row.studentNo} · ${row.college}',
          style: const TextStyle(color: AdminColors.muted),
        ),
        trailing: _RequirementProgress(row: row, items: _items),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<bool>(
              key: Key('track-${row.studentKey}'),
              segments: const [
                ButtonSegment(value: false, label: Text('Regular')),
                ButtonSegment(value: true, label: Text('Transferee')),
              ],
              selected: {row.transferee},
              showSelectedIcon: false,
              onSelectionChanged: (v) => _setTransferee(row, v.single),
            ),
          ),
          const SizedBox(height: 16),
          StudentRequirementChecklist(
            row: row,
            items: _items,
            busy: (item) => _busy.contains('${row.studentKey}/${item.id}'),
            onMark: (item, done) => _setMark(row, item, done),
            onUpload: (item) => _upload(row, item),
            onDownload: (item) => _download(row, item),
            onRemove: (item) => _removeFile(row, item),
          ),
        ],
      ),
    );
  }
}

class _RequirementProgress extends StatelessWidget {
  const _RequirementProgress({required this.row, required this.items});

  final RequirementRow row;
  final List<RequirementItem> items;

  @override
  Widget build(BuildContext context) {
    final mine = row.itemsOf(items);
    final done = mine.where((i) => row.marks[i.id]?.done == true).length;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${_trackLabel(row.transferee)} · $done/${mine.length}',
          style: const TextStyle(color: AdminColors.muted),
        ),
        const SizedBox(width: 16),
        Text(
          row.complete ? 'Complete' : 'Incomplete',
          style: TextStyle(
            color: row.complete ? AdminColors.success : AdminColors.muted,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// The documents of one student's list. Without [onMark] it is read-only.
class StudentRequirementChecklist extends StatelessWidget {
  const StudentRequirementChecklist({
    super.key,
    required this.row,
    required this.items,
    this.busy,
    this.onMark,
    this.onUpload,
    this.onDownload,
    this.onRemove,
  });

  final RequirementRow row;
  final List<RequirementItem> items;
  final bool Function(RequirementItem item)? busy;
  final void Function(RequirementItem item, bool done)? onMark;
  final void Function(RequirementItem item)? onUpload;
  final void Function(RequirementItem item)? onDownload;
  final void Function(RequirementItem item)? onRemove;

  @override
  Widget build(BuildContext context) {
    final mine = row.itemsOf(items);
    return Column(children: [for (final item in mine) _itemRow(item)]);
  }

  Widget _itemRow(RequirementItem item) {
    final mark = row.marks[item.id];
    final done = mark?.done == true;
    final isBusy = busy?.call(item) ?? false;
    final id = '${row.studentKey}-${item.id}';
    final fileName = mark?.fileName;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          if (onMark != null)
            Checkbox(
              key: Key('mark-$id'),
              value: done,
              onChanged: isBusy ? null : (v) => onMark!(item, v == true),
            )
          else
            Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(
                done ? Icons.check_circle : Icons.radio_button_unchecked,
                key: Key('status-$id'),
                size: 24,
                color: done ? AdminColors.success : AdminColors.muted,
                semanticLabel: done ? 'Submitted' : 'Not submitted',
              ),
            ),
          const SizedBox(width: 8),
          Expanded(child: Text(item.label)),
          if (fileName != null)
            onDownload == null
                ? Text(
                    fileName,
                    style: const TextStyle(color: AdminColors.muted),
                  )
                : TextButton(
                    key: Key('download-$id'),
                    onPressed: isBusy ? null : () => onDownload!(item),
                    child: Text(fileName),
                  ),
          if (fileName != null && onRemove != null)
            IconButton(
              key: Key('remove-$id'),
              tooltip: 'Remove file',
              icon: const Icon(Icons.close),
              onPressed: isBusy ? null : () => onRemove!(item),
            ),
          if (onUpload != null)
            IconButton(
              key: Key('upload-$id'),
              tooltip: fileName == null ? 'Upload file' : 'Replace file',
              icon: const Icon(Icons.upload_file),
              onPressed: isBusy ? null : () => onUpload!(item),
            ),
        ],
      ),
    );
  }
}

/// Read-only view of the requirements of the student linked to [userId], as
/// opened from an appointment.
Future<void> showStudentRequirementsDialog(
  BuildContext context, {
  required String userId,
  required String studentName,
  StudentRequirementsRepository? repository,
}) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text('Requirements · $studentName'),
    content: SizedBox(
      width: 560,
      child: FutureBuilder<RequirementPage>(
        future: (repository ?? StudentRequirementsRepository()).list(
          userId: userId,
        ),
        builder: (context, snap) {
          if (snap.hasError) return Text(_requirementError(snap.error!));
          final page = snap.data;
          if (page == null) {
            return const SizedBox(
              height: 64,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (page.rows.isEmpty) {
            return const Text(
              'No roster record is linked to this student, or the student is '
              'outside your assigned colleges.',
            );
          }
          final row = page.rows.single;
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${row.studentNo} · ${row.college}',
                  style: const TextStyle(color: AdminColors.muted),
                ),
                const SizedBox(height: 8),
                _RequirementProgress(row: row, items: page.items),
                const SizedBox(height: 16),
                StudentRequirementChecklist(row: row, items: page.items),
              ],
            ),
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  ),
);

import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../models/student_personal_info.dart';
import '../../../models/student_roster_models.dart';
import '../../../repositories/student_roster_repository.dart';
import '../services/admin_file_download.dart';
import '../services/admin_import_file_picker.dart';
import '../services/student_roster_file_parser.dart';
import '../theme/admin_theme.dart';
import '../widgets/student_roster_visuals.dart';

const _xlsxMime =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

const codesShownOnceWarning =
    'Codes are shown only once. Download them before leaving this page.';

typedef RosterFilePicker = Future<AdminImportFile?> Function();

/// Tracks whether freshly issued activation codes have been downloaded so the
/// portal shell can ask before navigating away.
class StudentRosterLeaveGuard {
  bool _undownloaded = false;

  /// An import or code-issuing call is running: codes may arrive at any
  /// moment and would be lost with the page.
  bool codesInFlight = false;

  bool get hasUndownloadedCodes => _undownloaded || codesInFlight;
  set hasUndownloadedCodes(bool value) => _undownloaded = value;

  Future<bool> confirmLeave(BuildContext context) async {
    if (!hasUndownloadedCodes) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Leave without downloading?'),
        content: Text(
          codesInFlight
              ? 'Activation codes are still being created. Leaving now '
                    'stops the import and the codes cannot be shown again. '
                    '$codesShownOnceWarning'
              : 'Activation codes from this import have not been downloaded '
                    'and cannot be shown again. $codesShownOnceWarning',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Stay on page'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Leave anyway'),
          ),
        ],
      ),
    );
    return leave == true;
  }
}

String _errorText(Object error) {
  if (error is FirebaseFunctionsException) {
    final message = error.message;
    return message == null || message.isEmpty
        ? 'The request failed (${error.code}).'
        : message;
  }
  return 'Something went wrong. Please try again.';
}

String _shortDate(DateTime d) {
  final l = d.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

final _dateKey = RegExp(r'^\d{4}-\d{2}-\d{2}$');
String _spellIfDate(String value) =>
    _dateKey.hasMatch(value) ? spelledDate(value) : value;

String _countsLine(Map<String, int> c) {
  final line =
      '${c['new'] ?? 0} new · ${c['updated'] ?? 0} updated · ${c['linked'] ?? 0} linked';
  final queued = c['emailsQueued'] ?? 0;
  return queued > 0
      ? '$line · $queued login email${queued == 1 ? '' : 's'} queued'
      : line;
}

const _yearLevels = [
  '1st Year',
  '2nd Year',
  '3rd Year',
  '4th Year',
  '5th Year',
];

/// Admin-only: import the registrar roster, issue activation slips and manage
/// roster rows.
class StudentRosterPage extends StatefulWidget {
  const StudentRosterPage({
    super.key,
    this.repository,
    this.pickFile = pickAdminImportFile,
    this.download = downloadAdminFile,
    this.leaveGuard,
  });

  final StudentRosterRepository? repository;
  final RosterFilePicker pickFile;
  final AdminFileDownloader download;
  final StudentRosterLeaveGuard? leaveGuard;

  @override
  State<StudentRosterPage> createState() => _StudentRosterPageState();
}

enum _Tab { roster, import, corrections, history, credentialRequests }

enum _PreviewFilter { all, errors, warnings, ready }

class _StudentRosterPageState extends State<StudentRosterPage> {
  late final StudentRosterRepository _repo =
      widget.repository ?? StudentRosterRepository();

  _Tab _tab = _Tab.roster;

  // ----------------------------------------------------------- roster tab
  final _search = TextEditingController();
  String _statusFilter = '';
  String _yearFilter = '';
  List<RosterRowView> _rosterRows = const [];
  ({int total, int activated, int notActivated})? _rosterSummary;
  String? _nextPageToken;
  bool _rosterLoading = false;
  int _rosterLoadSeq = 0;
  String? _rosterError;
  final Set<String> _busyRows = {};

  // ----------------------------------------------------------- import tab
  RosterImportMode _importMode = RosterImportMode.file;
  AdminImportFile? _file;
  RosterParseResult? _parsed;
  final List<ManualRosterRowControllers> _manualRows = [
    ManualRosterRowControllers(),
  ];
  ManualRosterValidation _manualValidation = validateManualRosterDrafts(
    const [],
  );
  AcademicOptions? _academicOptions;
  bool _academicLoading = false;
  List<RosterPreviewRow>? _previewRows;
  Map<String, int> _previewCounts = const {};
  _PreviewFilter _previewFilter = _PreviewFilter.all;
  final ScrollController _previewHorizontalScroll = ScrollController();
  bool _previewing = false;
  bool _importing = false;
  String _progress = '';
  String? _importError;
  Map<String, int>? _importCounts;
  RosterImportResult? _partial;
  int _partialFailedCount = 0;

  // ------------------------------------------------------- other tabs
  List<StudentCorrection>? _corrections;
  String? _correctionsError;
  final Map<String, ({String message, bool offerEdit})> _correctionIssues = {};
  final Set<String> _busyCorrections = {};
  List<RosterImportRecord>? _imports;
  String? _importsError;
  List<StudentCredentialRequestLog>? _credentialLogs;
  String? _credentialLogsError;

  @override
  void initState() {
    super.initState();
    _loadRoster();
  }

  @override
  void dispose() {
    _search.dispose();
    _previewHorizontalScroll.dispose();
    for (final row in _manualRows) {
      row.dispose();
    }
    super.dispose();
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  // ===================================================================
  // Build
  // ===================================================================

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 28, 28, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Import the registrar roster, review student records, and monitor '
            'student login credential requests.',
          ),
          const SizedBox(height: 18),
          _tabBar(),
          const SizedBox(height: 20),
          AnimatedSwitcher(
            duration: rosterAnimDuration(context),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: KeyedSubtree(
              key: ValueKey(_tab),
              child: switch (_tab) {
                _Tab.roster => _rosterTab(),
                _Tab.import => _importTab(),
                _Tab.corrections => _correctionsTab(),
                _Tab.history => _historyTab(),
                _Tab.credentialRequests => _credentialRequestLogTab(),
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabBar() {
    const items = {
      _Tab.roster: (label: 'Roster', icon: Icons.people_outline),
      _Tab.import: (label: 'Import', icon: Icons.upload_file_outlined),
      _Tab.corrections: (
        label: 'Corrections',
        icon: Icons.rule_folder_outlined,
      ),
      _Tab.history: (label: 'Import history', icon: Icons.history_outlined),
      _Tab.credentialRequests: (
        label: 'Credential Request Log',
        icon: Icons.mark_email_read_outlined,
      ),
    };
    final duration = rosterAnimDuration(
      context,
      const Duration(milliseconds: 180),
    );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in items.entries)
          ChoiceChip(
            showCheckmark: false,
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  e.value.icon,
                  size: 16,
                  color: _tab == e.key ? AdminColors.ink : AdminColors.muted,
                ),
                const SizedBox(width: 6),
                Text(e.value.label),
              ],
            ),
            selected: _tab == e.key,
            selectedColor: AdminColors.accentSoft,
            side: BorderSide(
              color: _tab == e.key
                  ? AdminColors.accentStrong
                  : AdminColors.border,
            ),
            onSelected: (_) => _openTab(e.key),
          ),
        if (_tab == _Tab.import && (_previewing || _importing))
          AnimatedOpacity(
            duration: duration,
            opacity: 1,
            child: const RosterSemanticPill(
              label: 'Working...',
              tone: RosterBadgeTone.blue,
              icon: Icons.sync,
            ),
          ),
      ],
    );
  }

  void _openTab(_Tab tab) {
    setState(() => _tab = tab);
    switch (tab) {
      case _Tab.import:
        if (_importMode == RosterImportMode.manual) _ensureAcademicOptions();
      case _Tab.corrections:
        if (_corrections == null) _loadCorrections();
      case _Tab.history:
        if (_imports == null) _loadImports();
      case _Tab.credentialRequests:
        if (_credentialLogs == null) _loadCredentialLogs();
      case _Tab.roster:
        break;
    }
  }

  Widget _error(String message) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(message, style: const TextStyle(color: AdminColors.danger)),
  );

  Widget _loading() => const Padding(
    padding: EdgeInsets.all(24),
    child: Center(child: CircularProgressIndicator()),
  );

  // ===================================================================
  // Roster tab
  // ===================================================================

  Future<void> _loadRoster({bool more = false}) async {
    if (more && _rosterLoading) return;
    final seq = ++_rosterLoadSeq;
    final search = _search.text.trim();
    final status = _statusFilter;
    final yearLevel = _yearFilter;
    final pageToken = more ? _nextPageToken : null;
    setState(() {
      _rosterLoading = true;
      _rosterError = null;
      if (!more) {
        _rosterRows = const [];
        _nextPageToken = null;
      }
    });
    try {
      final page = await _repo.listRoster(
        search: search,
        status: status,
        yearLevel: yearLevel,
        pageToken: pageToken,
      );
      if (!mounted || seq != _rosterLoadSeq) return;
      final summary = _repo.lastRosterSummary;
      setState(() {
        _rosterRows = more ? [..._rosterRows, ...page.rows] : page.rows;
        _nextPageToken = page.nextPageToken;
        if (!more) _rosterSummary = summary;
      });
    } catch (e) {
      if (mounted && seq == _rosterLoadSeq) {
        setState(() => _rosterError = _errorText(e));
      }
    } finally {
      if (mounted && seq == _rosterLoadSeq) {
        setState(() => _rosterLoading = false);
      }
    }
  }

  Widget _rosterTab() {
    final loadedActivatedCount = _rosterRows
        .where((r) => r.status != 'deactivated' && r.activated)
        .length;
    final loadedNotActivatedCount = _rosterRows
        .where((r) => r.status != 'deactivated' && !r.activated)
        .length;
    final summary = _rosterSummary;
    final totalCount = summary?.total ?? _rosterRows.length;
    final activatedCount = summary?.activated ?? loadedActivatedCount;
    final notActivatedCount = summary?.notActivated ?? loadedNotActivatedCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RosterSummaryMetricsStrip(
          totalLoaded: totalCount,
          totalLabel: summary != null ? 'All records' : 'Loaded records',
          activatedCount: activatedCount,
          notActivatedCount: notActivatedCount,
          selectedCount: 0,
          activeStatusFilter: _statusFilter,
          onToggleStatusFilter: (next) {
            if (_statusFilter == next &&
                !_rosterLoading &&
                _rosterError == null) {
              return;
            }
            setState(() => _statusFilter = next);
            _loadRoster();
          },
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 300,
              child: TextField(
                controller: _search,
                onSubmitted: (_) => _loadRoster(),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search name or Student No.',
                ),
              ),
            ),
            SizedBox(
              width: 230,
              child: DropdownButtonFormField<String>(
                key: ValueKey('status-$_statusFilter'),
                isExpanded: true,
                initialValue: _statusFilter,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(value: '', child: Text('All statuses')),
                  DropdownMenuItem(
                    value: 'notActivated',
                    child: Text('Not activated'),
                  ),
                  DropdownMenuItem(
                    value: 'activated',
                    child: Text('Activated'),
                  ),
                  DropdownMenuItem(
                    value: 'infoIncomplete',
                    child: Text('Info incomplete'),
                  ),
                  DropdownMenuItem(
                    value: 'deactivated',
                    child: Text('Deactivated'),
                  ),
                ],
                onChanged: (v) {
                  setState(() => _statusFilter = v ?? '');
                  _loadRoster();
                },
              ),
            ),
            SizedBox(
              width: 190,
              child: DropdownButtonFormField<String>(
                key: ValueKey('year-$_yearFilter'),
                isExpanded: true,
                initialValue: _yearFilter,
                decoration: const InputDecoration(labelText: 'Year level'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('All years')),
                  for (final y in _yearLevels)
                    DropdownMenuItem(value: y, child: Text(y)),
                ],
                onChanged: (v) {
                  setState(() => _yearFilter = v ?? '');
                  _loadRoster();
                },
              ),
            ),
            OutlinedButton.icon(
              onPressed: _rosterLoading ? null : () => _loadRoster(),
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_rosterError != null) _error(_rosterError!),
        if (_rosterRows.isEmpty && !_rosterLoading && _rosterError == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('No roster records match these filters.'),
          ),
        for (final row in _rosterRows) _rosterRowTile(row),
        if (_rosterLoading) _loading(),
        if (_nextPageToken != null && !_rosterLoading)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton(
              onPressed: () => _loadRoster(more: true),
              child: const Text('Load more'),
            ),
          ),
      ],
    );
  }

  String _statusLabel(RosterRowView r) {
    if (r.status == 'deactivated') return 'Deactivated';
    if (!r.activated) return 'Not activated';
    return r.personalInfoComplete ? 'Activated' : 'Activated · info incomplete';
  }

  RosterBadgeTone _statusTone(RosterRowView r) {
    if (r.status == 'deactivated') return RosterBadgeTone.red;
    if (!r.activated) return RosterBadgeTone.amber;
    return r.personalInfoComplete
        ? RosterBadgeTone.green
        : RosterBadgeTone.blue;
  }

  IconData _statusIcon(RosterRowView r) {
    if (r.status == 'deactivated') return Icons.block_outlined;
    if (!r.activated) return Icons.schedule_outlined;
    return r.personalInfoComplete
        ? Icons.verified_user_outlined
        : Icons.info_outline;
  }

  Widget _rosterRowTile(RosterRowView row) {
    final busy = _busyRows.contains(row.studentNo);
    final deactivated = row.status == 'deactivated';
    return AnimatedContainer(
      duration: rosterAnimDuration(context, const Duration(milliseconds: 160)),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AdminColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.border, width: 1),
      ),
      child: ListTile(
        title: Text(
          '${row.name} · ${row.studentNo}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${row.college} · ${row.course} · ${row.yearLevel}'),
              RosterSemanticPill(
                label: _statusLabel(row),
                tone: _statusTone(row),
                icon: _statusIcon(row),
                compact: true,
              ),
            ],
          ),
        ),
        trailing: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : PopupMenuButton<String>(
                tooltip: 'Actions for ${row.studentNo}',
                onSelected: (v) => _rowAction(row, v),
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  if (!deactivated)
                    const PopupMenuItem(
                      value: 'resend',
                      child: Text('Resend login email'),
                    ),
                  if (!row.activated)
                    const PopupMenuItem(
                      value: 'lock',
                      child: Text('Reset setup lock'),
                    ),
                  if (row.activated)
                    const PopupMenuItem(
                      value: 'revoke',
                      child: Text('Revoke activation'),
                    ),
                  PopupMenuItem(
                    value: 'toggle',
                    child: Text(deactivated ? 'Reactivate' : 'Deactivate'),
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _rowAction(RosterRowView row, String action) async {
    switch (action) {
      case 'edit':
        await _editRecord(
          studentNo: row.studentNo,
          name: row.name,
          college: row.college,
          course: row.course,
          yearLevel: row.yearLevel,
        );
      case 'resend':
        await _guarded(row.studentNo, () async {
          final outcome = await _repo.resendLogin(row.studentNo);
          _toast(switch (outcome) {
            ResendLoginOutcome.sent =>
              "New login emailed to the student's email on file.",
            ResendLoginOutcome.alreadyActivated =>
              'Not sent: this student already set a password. They can use '
                  'Forgot password in the app.',
            ResendLoginOutcome.noEmail =>
              'Not sent: no email on file. Re-import this student with an '
                  'Email to add one.',
            ResendLoginOutcome.inactive =>
              'Not sent: this student is deactivated.',
            ResendLoginOutcome.notSent =>
              'Not sent: the email on file belongs to another account, or a '
                  'login is being created. Try again in a few minutes.',
          });
        });
      case 'lock':
        await _guarded(row.studentNo, () async {
          await _repo.resetActivationLock(row.studentNo);
          _toast('Setup lock reset for ${row.studentNo}.');
        });
      case 'revoke':
        await _revoke(row);
      case 'toggle':
        final deactivating = row.status != 'deactivated';
        final ok = await _confirm(
          title: deactivating ? 'Deactivate student?' : 'Reactivate student?',
          body: deactivating
              ? '${row.name} (${row.studentNo}) will no longer be able to '
                    'activate or use this roster record.'
              : '${row.name} (${row.studentNo}) will be able to use this '
                    'roster record again.',
          confirmLabel: deactivating ? 'Deactivate' : 'Reactivate',
        );
        if (!ok) return;
        await _guarded(row.studentNo, () async {
          await _repo.setRosterStatus(row.studentNo, active: !deactivating);
          _toast(
            deactivating ? 'Student deactivated.' : 'Student reactivated.',
          );
        }, reload: true);
    }
  }

  Future<void> _guarded(
    String studentNo,
    Future<void> Function() body, {
    bool reload = false,
  }) async {
    setState(() => _busyRows.add(studentNo));
    try {
      await body();
      if (reload && mounted) {
        setState(() => _busyRows.remove(studentNo));
        await _loadRoster();
      }
    } catch (e) {
      _toast(_errorText(e));
    } finally {
      if (mounted) setState(() => _busyRows.remove(studentNo));
    }
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String confirmLabel,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<String?> _askReason({
    required String title,
    required String body,
    required String confirmLabel,
  }) => showDialog<String>(
    context: context,
    builder: (_) =>
        _ReasonDialog(title: title, body: body, confirmLabel: confirmLabel),
  );

  // ------------------------------------------------------------ revoke

  Future<void> _revoke(RosterRowView row) async {
    final reason = await _askReason(
      title: 'Revoke activation?',
      body:
          '${row.name} (${row.studentNo}) will lose access to the claimed '
          'account. The data is kept and the student can set up the account '
          'again. Enter the reason for the audit log.',
      confirmLabel: 'Revoke activation',
    );
    if (reason == null || !mounted) return;
    setState(() => _busyRows.add(row.studentNo));
    try {
      await _repo.revokeActivation(row.studentNo, reason);
      if (!mounted) return;
      setState(() => _busyRows.remove(row.studentNo));
      _toast('Activation revoked. The student can set up the account again.');
      await _loadRoster();
    } catch (e) {
      if (mounted) setState(() => _busyRows.remove(row.studentNo));
      _toast(_errorText(e));
    }
  }

  // -------------------------------------------------------------- edit

  Future<void> _editRecord({
    required String studentNo,
    required String name,
    String college = '',
    String course = '',
    String yearLevel = '',
  }) async {
    final fields = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _EditRecordDialog(
        studentNo: studentNo,
        name: name,
        college: college,
        course: course,
        yearLevel: yearLevel,
      ),
    );
    if (fields == null || fields.isEmpty || !mounted) return;
    await _guarded(studentNo, () async {
      await _repo.updateRosterRecord(studentNo, fields);
      _toast('Roster record updated.');
    }, reload: true);
  }

  // ===================================================================
  // Import tab
  // ===================================================================

  bool get _hasBlockingFileProblems {
    final p = _parsed;
    return p == null || p.hasBlockingProblems;
  }

  Future<void> _chooseFile() async {
    try {
      final file = await widget.pickFile();
      if (file == null || !mounted) return;
      final parsed = parseRosterFile(file.name, file.bytes);
      setState(() {
        _file = file;
        _parsed = parsed;
        _previewRows = null;
        _previewCounts = const {};
        _importError = null;
        _importCounts = null;
        _partial = null;
      });
    } catch (e) {
      if (mounted) setState(() => _importError = _errorText(e));
    }
  }

  void _downloadTemplate() {
    try {
      widget.download(
        'student_roster_template.xlsx',
        buildRosterTemplateXlsx(),
        _xlsxMime,
      );
    } catch (_) {
      _toast('The template could not be downloaded.');
    }
  }

  Future<void> _preview() async {
    final file = _file;
    final parsed = _parsed;
    if (file == null || parsed == null || _hasBlockingFileProblems) return;
    setState(() {
      _previewing = true;
      _previewFilter = _PreviewFilter.all;
      _importError = null;
    });
    try {
      final rows = <RosterPreviewRow>[];
      final counts = <String, int>{};
      var offset = 0;
      for (final chunk in chunkRows(parsed.rows)) {
        final result = await _repo.previewImport(file.name, chunk);
        for (final r in result.rows) {
          rows.add(
            RosterPreviewRow(
              index: r.index + offset,
              studentNo: r.studentNo,
              kind: r.kind,
              changes: r.changes,
              errors: r.errors,
              warnings: r.warnings,
            ),
          );
        }
        for (final e in result.counts.entries) {
          counts[e.key] = (counts[e.key] ?? 0) + e.value;
        }
        offset += chunk.length;
      }
      if (!mounted) return;
      setState(() {
        _previewRows = rows;
        _previewCounts = counts;
      });
    } catch (e) {
      if (mounted) setState(() => _importError = _errorText(e));
    } finally {
      if (mounted) setState(() => _previewing = false);
    }
  }

  bool get _previewHasErrors {
    final rows = _previewRows;
    if (rows == null) return true;
    return (_previewCounts['error'] ?? 0) > 0 ||
        rows.any((r) => r.kind == RosterPreviewKind.error);
  }

  Future<void> _commit() async {
    final file = _file;
    final parsed = _parsed;
    if (file == null ||
        parsed == null ||
        _previewRows == null ||
        _previewHasErrors ||
        _importing) {
      return;
    }
    final chunks = chunkRows(parsed.rows);
    setState(() {
      _importing = true;
      _importError = null;
      _importCounts = null;
      _partial = null;
    });
    final totals = <String, int>{};
    try {
      for (var i = 0; i < chunks.length; i++) {
        if (!mounted) break;
        if (mounted) {
          setState(
            () => _progress = 'Importing part ${i + 1} of ${chunks.length}…',
          );
        }
        final result = await _repo.commitImport(file.name, chunks[i]);
        if (!mounted) break;
        for (final e in result.counts.entries) {
          totals[e.key] = (totals[e.key] ?? 0) + e.value;
        }
        if (result.isPartial) {
          if (mounted) {
            setState(() {
              _partial = result;
              _partialFailedCount = result.failedRows.length;
            });
          }
          break;
        }
      }
    } catch (e) {
      if (mounted) {
        final aborted = e is FirebaseFunctionsException && e.code == 'aborted';
        setState(
          () => _importError = aborted
              ? 'Roster records may already have been saved, but finalizing '
                    'the import log failed. Check Import history and existing '
                    'roster records before re-uploading this file.'
              : '${_errorText(e)} Some rows may already have been saved. '
                    'Check Import history before retrying or re-uploading this '
                    'file.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _importing = false;
          _progress = '';
          _importCounts = totals.isEmpty && _importError != null
              ? null
              : totals;
          _parsed = null;
          _previewRows = null;
          _file = null;
          if (_importMode == RosterImportMode.manual &&
              _importError == null &&
              _partial == null) {
            _resetManualRowsToSingleEmpty();
          }
        });
        _imports = null;
        _loadRoster();
        if (_importError == null && _partial == null && totals.isNotEmpty) {
          _toast('Roster imported successfully.');
        }
      }
    }
  }

  Future<void> _ensureAcademicOptions() async {
    if (_academicOptions != null || _academicLoading) return;
    _academicLoading = true;
    try {
      final options = await _repo.listAcademicOptions();
      if (mounted) setState(() => _academicOptions = options);
    } catch (_) {
      // Quick-pick suggestions are optional; manual fields remain editable.
    } finally {
      _academicLoading = false;
    }
  }

  String _manualSourceName() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'manual_bulk_entry_${now.year}-${two(now.month)}-${two(now.day)}.csv';
  }

  void _switchImportMode(RosterImportMode mode) {
    if (_importMode == mode || _importing || _previewing) return;
    setState(() {
      _importMode = mode;
      _previewRows = null;
      _previewCounts = const {};
      _importError = null;
      if (mode == RosterImportMode.manual) {
        _file = null;
        _parsed = null;
        _recomputeManualValidation(notify: false);
      }
    });
    if (mode == RosterImportMode.manual) {
      _ensureAcademicOptions();
    }
  }

  void _recomputeManualValidation({bool notify = true}) {
    final validation = validateManualRosterDrafts([
      for (final row in _manualRows) row.toDraftMap(),
    ]);
    if (!notify) {
      _manualValidation = validation;
      return;
    }
    setState(() {
      _manualValidation = validation;
      _parsed = null;
      _file = null;
      _previewRows = null;
      _previewCounts = const {};
      _importError = null;
      _importCounts = null;
      _partial = null;
    });
  }

  void _addManualRows(int count) {
    setState(() {
      for (var i = 0; i < count; i++) {
        _manualRows.add(ManualRosterRowControllers());
      }
      _manualValidation = validateManualRosterDrafts([
        for (final row in _manualRows) row.toDraftMap(),
      ]);
      _previewRows = null;
      _previewCounts = const {};
    });
  }

  void _duplicateManualRow(int index) {
    if (index < 0 || index >= _manualRows.length) return;
    final copy = _manualRows[index].toDraftMap();
    copy['studentNo'] = '';
    copy['email'] = '';
    setState(() {
      _manualRows.insert(index + 1, ManualRosterRowControllers(initial: copy));
      _manualValidation = validateManualRosterDrafts([
        for (final row in _manualRows) row.toDraftMap(),
      ]);
      _previewRows = null;
      _previewCounts = const {};
    });
  }

  void _removeManualRow(int index) {
    if (_manualRows.length <= 1 || index < 0 || index >= _manualRows.length) {
      return;
    }
    final removed = _manualRows.removeAt(index);
    removed.dispose();
    _recomputeManualValidation();
  }

  void _resetManualRowsToSingleEmpty() {
    for (final row in _manualRows) {
      row.dispose();
    }
    _manualRows
      ..clear()
      ..add(ManualRosterRowControllers());
    _manualValidation = validateManualRosterDrafts(const []);
  }

  void _clearManualRows() {
    setState(() {
      _resetManualRowsToSingleEmpty();
      _previewRows = null;
      _previewCounts = const {};
      _importError = null;
    });
  }

  ({bool ok, String? error, int addedCount}) _applyBulkPaste(
    String rawText, {
    required bool replaceExisting,
  }) {
    final parsed = parseRosterBulkText(rawText);
    if (parsed.fileErrors.isNotEmpty) {
      return (ok: false, error: parsed.fileErrors.first, addedCount: 0);
    }
    setState(() {
      final hasOnlyBlankInitial =
          _manualRows.length == 1 && _manualValidation.nonEmptyCount == 0;
      if (replaceExisting || hasOnlyBlankInitial) {
        for (final row in _manualRows) {
          row.dispose();
        }
        _manualRows.clear();
      }
      for (final row in parsed.rows) {
        _manualRows.add(ManualRosterRowControllers(initial: row));
      }
      _manualValidation = validateManualRosterDrafts([
        for (final row in _manualRows) row.toDraftMap(),
      ]);
      _previewRows = null;
      _previewCounts = const {};
      _importError = null;
      _importCounts = null;
      _partial = null;
    });
    return (ok: true, error: null, addedCount: parsed.rows.length);
  }

  Future<void> _previewManual() async {
    final validation = validateManualRosterDrafts([
      for (final row in _manualRows) row.toDraftMap(),
    ]);
    setState(() => _manualValidation = validation);
    if (validation.hasBlockingIssues) return;
    final parsed = validation.toParseResult();
    setState(() {
      _file = AdminImportFile(name: _manualSourceName(), bytes: Uint8List(0));
      _parsed = parsed;
      _previewRows = null;
      _previewCounts = const {};
      _importError = null;
      _importCounts = null;
      _partial = null;
    });
    await _preview();
  }

  Widget _importTab() {
    final parsed = _parsed;
    final file = _file;
    final hasPreparedRows = _importMode == RosterImportMode.file
        ? parsed != null &&
              parsed.rows.isNotEmpty &&
              !parsed.hasBlockingProblems
        : !_manualValidation.hasBlockingIssues;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ImportPipelineSteps(
          hasPreparedRows: hasPreparedRows,
          hasPreview: _previewRows != null,
          hasImported: _importCounts != null,
          isBusy: _previewing || _importing,
        ),
        const SizedBox(height: 16),
        ImportSourceModeToggle(
          mode: _importMode,
          enabled: !_previewing && !_importing,
          onChanged: _switchImportMode,
        ),
        const SizedBox(height: 16),
        AnimatedSwitcher(
          duration: rosterAnimDuration(context),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: _importMode == RosterImportMode.file
              ? KeyedSubtree(
                  key: const ValueKey('file_mode'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          FilledButton.icon(
                            onPressed: _importing || _previewing
                                ? null
                                : _chooseFile,
                            icon: const Icon(Icons.upload_file_outlined),
                            label: const Text('Choose roster file'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _downloadTemplate,
                            icon: const Icon(Icons.download_outlined),
                            label: const Text('Download template'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Accepts .xlsx or .csv using the template columns.',
                      ),
                      if (parsed != null && file != null) ...[
                        const SizedBox(height: 16),
                        _fileCard(file, parsed),
                      ],
                    ],
                  ),
                )
              : KeyedSubtree(
                  key: const ValueKey('manual_mode'),
                  child: ManualBulkImportPanel(
                    rows: _manualRows,
                    validation: _manualValidation,
                    academicOptions: _academicOptions,
                    yearLevels: _yearLevels,
                    busy: _previewing || _importing,
                    onRowsChanged: _recomputeManualValidation,
                    onAddRow: () => _addManualRows(1),
                    onAddFiveRows: () => _addManualRows(5),
                    onDuplicateRow: _duplicateManualRow,
                    onRemoveRow: _removeManualRow,
                    onClearAll: _clearManualRows,
                    onApplyBulkPaste: _applyBulkPaste,
                    onDownloadTemplate: _downloadTemplate,
                    onPreview: _previewManual,
                  ),
                ),
        ),
        if (_importError != null) _error(_importError!),
        if (_partial != null) _partialBanner(_partial!),
        if (_importCounts != null) _summaryCard(),
        if (_previewRows != null) ...[
          const SizedBox(height: 16),
          _previewCard(),
        ],
      ],
    );
  }

  Widget _partialBanner(RosterImportResult result) => Card(
    color: const Color(0xFFFFF1D6),
    margin: const EdgeInsets.only(top: 16),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: AdminColors.accentStrong,
              ),
              SizedBox(width: 8),
              Text(
                'Import only partly completed',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (result.message != null) Text(result.message!),
          Text('Committed: ${_countsLine(_importCounts ?? result.counts)}'),
          Text('$_partialFailedCount row(s) were not imported.'),
          const Text(
            'No further parts were sent. Fix the file and import it again.',
          ),
        ],
      ),
    ),
  );

  Widget _summaryCard() => Card(
    margin: const EdgeInsets.only(top: 16),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _countsLine(_importCounts!),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ],
      ),
    ),
  );

  Widget _fileCard(AdminImportFile file, RosterParseResult parsed) {
    final dupes = parsed.duplicateStudentNos;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              file.name,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            Text('${parsed.rows.length} student row(s) found'),
            for (final e in parsed.fileErrors) _error(e),
            if (dupes.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text(
                'Duplicate Student No. in this file:',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              for (final e in dupes.entries)
                _error('${e.key} appears on rows ${e.value.join(', ')}'),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _hasBlockingFileProblems || _previewing || _importing
                  ? null
                  : _preview,
              icon: _previewing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.visibility_outlined),
              label: const Text('Preview'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _previewCard() {
    final rows = _previewRows!;
    final parsed = _parsed;
    final errorCount = rows.where((r) => r.errors.isNotEmpty).length;
    final warningCount = rows.where((r) => r.warnings.isNotEmpty).length;
    final readyCount = rows.where((r) => r.errors.isEmpty).length;
    final filteredRows = switch (_previewFilter) {
      _PreviewFilter.all => rows,
      _PreviewFilter.errors => rows.where((r) => r.errors.isNotEmpty).toList(),
      _PreviewFilter.warnings =>
        rows.where((r) => r.warnings.isNotEmpty).toList(),
      _PreviewFilter.ready => rows.where((r) => r.errors.isEmpty).toList(),
    };

    String rawValue(int rowIndex, String key) {
      if (parsed == null || rowIndex < 0 || rowIndex >= parsed.rows.length) {
        return '';
      }
      return (parsed.rows[rowIndex][key] ?? '').trim();
    }

    Widget cellText(String value, {bool bold = false, Color? color}) => Text(
      value.isEmpty ? '—' : value,
      style: TextStyle(
        fontSize: 13,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        color: value.isEmpty ? AdminColors.muted : (color ?? AdminColors.ink),
      ),
    );

    Widget reviewNotesCell(RosterPreviewRow r) {
      final hasNotes =
          r.changes.isNotEmpty || r.warnings.isNotEmpty || r.errors.isNotEmpty;
      if (!hasNotes) {
        return const Text(
          'Ready',
          style: TextStyle(
            fontSize: 12,
            color: AdminColors.greenFg,
            fontWeight: FontWeight.w600,
          ),
        );
      }
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final c in r.changes.entries)
                Text(
                  '${c.key}: ${_spellIfDate(c.value.from)} → '
                  '${_spellIfDate(c.value.to)}',
                  style: const TextStyle(fontSize: 12),
                ),
              for (final w in r.warnings)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 15,
                      color: AdminColors.accentStrong,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        w,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AdminColors.accentStrong,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              for (final e in r.errors)
                Text(
                  e,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AdminColors.danger,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final table = Scrollbar(
      controller: _previewHorizontalScroll,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _previewHorizontalScroll,
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 18,
          horizontalMargin: 12,
          dataRowMinHeight: 46,
          dataRowMaxHeight: double.infinity,
          headingRowColor: WidgetStateProperty.all(AdminColors.surfaceMuted),
          columns: [
            const DataColumn(label: Text('Row')),
            const DataColumn(label: Text('Status')),
            for (final header in rosterTemplateHeaders)
              DataColumn(label: Text(header)),
            const DataColumn(label: Text('Review notes')),
          ],
          rows: [
            for (final r in filteredRows)
              () {
                final (label, rowTone) = switch (r.kind) {
                  RosterPreviewKind.newRow => ('New', RosterBadgeTone.green),
                  RosterPreviewKind.update => ('Update', RosterBadgeTone.blue),
                  RosterPreviewKind.link => (
                    'Links account',
                    RosterBadgeTone.amber,
                  ),
                  RosterPreviewKind.error => ('Error', RosterBadgeTone.red),
                };
                final displayRow = _importMode == RosterImportMode.manual
                    ? r.index + 1
                    : r.index + 2;
                final studentNo = rawValue(r.index, 'studentNo').isNotEmpty
                    ? rawValue(r.index, 'studentNo')
                    : r.studentNo;
                final rawDob = rawValue(r.index, 'dateOfBirth');
                final rowColor = r.errors.isNotEmpty
                    ? AdminColors.danger.withValues(alpha: 0.05)
                    : r.warnings.isNotEmpty
                    ? AdminColors.accentSoft.withValues(alpha: 0.35)
                    : null;
                return DataRow(
                  color: rowColor == null
                      ? null
                      : WidgetStateProperty.all(rowColor),
                  cells: [
                    DataCell(cellText('$displayRow', bold: true)),
                    DataCell(
                      RosterSemanticPill(
                        label: label,
                        tone: rowTone,
                        compact: true,
                      ),
                    ),
                    DataCell(cellText(studentNo, bold: true)),
                    DataCell(cellText(rawValue(r.index, 'surname'))),
                    DataCell(cellText(rawValue(r.index, 'firstName'))),
                    DataCell(cellText(rawValue(r.index, 'middleName'))),
                    DataCell(cellText(_spellIfDate(rawDob))),
                    DataCell(cellText(rawValue(r.index, 'college'))),
                    DataCell(cellText(rawValue(r.index, 'course'))),
                    DataCell(cellText(rawValue(r.index, 'yearLevel'))),
                    DataCell(cellText(rawValue(r.index, 'email'))),
                    DataCell(reviewNotesCell(r)),
                  ],
                );
              }(),
          ],
        ),
      ),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                RosterSemanticPill(
                  label: 'New ${_previewCounts['new'] ?? 0}',
                  tone: RosterBadgeTone.green,
                  icon: Icons.person_add_alt_1_outlined,
                ),
                RosterSemanticPill(
                  label: 'Update ${_previewCounts['update'] ?? 0}',
                  tone: RosterBadgeTone.blue,
                  icon: Icons.sync_alt_rounded,
                ),
                RosterSemanticPill(
                  label: 'Links account ${_previewCounts['link'] ?? 0}',
                  tone: RosterBadgeTone.amber,
                  icon: Icons.link_rounded,
                ),
                RosterSemanticPill(
                  label: 'Error ${_previewCounts['error'] ?? 0}',
                  tone: (_previewCounts['error'] ?? 0) > 0
                      ? RosterBadgeTone.red
                      : RosterBadgeTone.neutral,
                  icon: Icons.error_outline,
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Review every row below against the roster template before importing.',
              style: TextStyle(color: AdminColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in [
                  (filter: _PreviewFilter.all, label: 'All (${rows.length})'),
                  (
                    filter: _PreviewFilter.errors,
                    label: 'Errors ($errorCount)',
                  ),
                  (
                    filter: _PreviewFilter.warnings,
                    label: 'Warnings ($warningCount)',
                  ),
                  (filter: _PreviewFilter.ready, label: 'Ready ($readyCount)'),
                ])
                  ChoiceChip(
                    showCheckmark: false,
                    label: Text(option.label),
                    selected: _previewFilter == option.filter,
                    onSelected: (_) =>
                        setState(() => _previewFilter = option.filter),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (filteredRows.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No preview rows match the selected filter.'),
              )
            else if (filteredRows.length > 8)
              SizedBox(height: 420, child: SingleChildScrollView(child: table))
            else
              table,
            const SizedBox(height: 12),
            if (_previewHasErrors)
              Text(
                _importMode == RosterImportMode.manual
                    ? 'Fix the error rows above and preview again. '
                          'Nothing is imported while any row has an error.'
                    : 'Fix the error rows in your file and choose it again. '
                          'Nothing is imported while any row has an error.',
              ),
            if (_progress.isNotEmpty) Text(_progress),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _previewHasErrors || _importing ? null : _commit,
              icon: _importing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.playlist_add_check),
              label: const Text('Import'),
            ),
          ],
        ),
      ),
    );
  }

  // ===================================================================
  // Corrections tab
  // ===================================================================

  Future<void> _loadCorrections() async {
    setState(() => _correctionsError = null);
    try {
      final list = await _repo.listCorrections(pendingOnly: true);
      if (mounted) setState(() => _corrections = list);
    } catch (e) {
      if (mounted) {
        setState(() {
          _corrections = const [];
          _correctionsError = _errorText(e);
        });
      }
    }
  }

  Widget _correctionsTab() {
    final list = _corrections;
    if (list == null) return _loading();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_correctionsError != null) _error(_correctionsError!),
        if (list.isEmpty && _correctionsError == null)
          const Text('No pending correction requests.'),
        for (final c in list) _correctionCard(c),
      ],
    );
  }

  Widget _correctionCard(StudentCorrection c) {
    final issue = _correctionIssues[c.id];
    final busy = _busyCorrections.contains(c.id);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${c.studentName.isEmpty ? 'Student' : c.studentName} · ${c.studentNo}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            Text(
              '${c.field}: ${_spellIfDate(c.currentValue)} → '
              '${_spellIfDate(c.requestedValue)}',
            ),
            Text('Reason: ${c.reason}'),
            if (issue != null) ...[
              const SizedBox(height: 8),
              _error(issue.message),
              if (issue.offerEdit)
                OutlinedButton.icon(
                  onPressed: () => _editRecord(
                    studentNo: c.studentNo,
                    name: c.studentName,
                    college: c.field == 'college' ? c.requestedValue : '',
                    course: c.field == 'course' ? c.requestedValue : '',
                  ),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit record'),
                ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: busy ? null : () => _approve(c),
                  child: const Text('Approve'),
                ),
                OutlinedButton(
                  onPressed: busy ? null : () => _reject(c),
                  child: const Text('Reject'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _approve(StudentCorrection c) async {
    setState(() => _busyCorrections.add(c.id));
    try {
      await _repo.reviewCorrection(c.id, approve: true);
      _afterReview(c, 'Correction approved.');
    } on FirebaseFunctionsException catch (e) {
      final academic = c.field == 'college' || c.field == 'course';
      if (mounted) {
        setState(
          () => _correctionIssues[c.id] = (
            message: _errorText(e),
            offerEdit: e.code == 'failed-precondition' && academic,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _correctionIssues[c.id] = (
            message: _errorText(e),
            offerEdit: false,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyCorrections.remove(c.id));
    }
  }

  Future<void> _reject(StudentCorrection c) async {
    final reason = await _askReason(
      title: 'Reject correction?',
      body:
          'Tell ${c.studentName.isEmpty ? 'the student' : c.studentName} '
          'why this change was not accepted.',
      confirmLabel: 'Reject',
    );
    if (reason == null || !mounted) return;
    setState(() => _busyCorrections.add(c.id));
    try {
      await _repo.reviewCorrection(c.id, approve: false, reason: reason);
      _afterReview(c, 'Correction rejected.');
    } catch (e) {
      _toast(_errorText(e));
    } finally {
      if (mounted) setState(() => _busyCorrections.remove(c.id));
    }
  }

  void _afterReview(StudentCorrection c, String message) {
    if (!mounted) return;
    setState(() {
      _corrections = [
        for (final x in _corrections ?? const <StudentCorrection>[])
          if (x.id != c.id) x,
      ];
      _correctionIssues.remove(c.id);
    });
    _toast(message);
  }

  // ===================================================================
  // History + legacy tabs
  // ===================================================================

  Future<void> _loadImports() async {
    setState(() => _importsError = null);
    try {
      final list = await _repo.listImports();
      if (mounted) setState(() => _imports = list);
    } catch (e) {
      if (mounted) {
        setState(() {
          _imports = const [];
          _importsError = _errorText(e);
        });
      }
    }
  }

  ({String label, Color fg, Color bg}) _historyStatusStyle(
    RosterImportRecord record,
  ) {
    if (record.status == RosterImportHistoryStatus.partial &&
        record.failureCode == 'finalization-failed') {
      return (
        label: 'Needs attention',
        fg: AdminColors.danger,
        bg: const Color(0xFFFBEAEA),
      );
    }
    return switch (record.status) {
      RosterImportHistoryStatus.complete => (
        label: 'Complete',
        fg: AdminColors.success,
        bg: const Color(0xFFE7F2EC),
      ),
      RosterImportHistoryStatus.partial => (
        label: 'Partially imported',
        fg: AdminColors.accentStrong,
        bg: AdminColors.accentFaint,
      ),
      RosterImportHistoryStatus.pending => (
        label: 'Not finalized',
        fg: AdminColors.accentStrong,
        bg: AdminColors.accentFaint,
      ),
      RosterImportHistoryStatus.unknown => (
        label: 'Status unavailable',
        fg: AdminColors.muted,
        bg: AdminColors.surfaceMuted,
      ),
    };
  }

  String _historyFailureMessage(String? failureCode) => switch (failureCode) {
    'time-budget-exceeded' =>
      'Stopped within execution time limits; remaining rows were not imported.',
    'concurrent-conflict' =>
      'Stopped because a roster or student record changed concurrently.',
    'appointment-sync-overflow' =>
      'Stopped because a linked student has too many appointments for one transaction.',
    _ => 'Stopped partway while saving updates.',
  };

  String _historyDetails(RosterImportRecord record) {
    final e = record.emails;
    final emails = e.isEmpty
        ? ''
        : '\nLogin emails: ${e['sent'] ?? 0} sent · ${e['failed'] ?? 0} '
              'failed · ${e['skipped'] ?? 0} skipped';
    return '${_historyStatusDetails(record)}$emails';
  }

  String _historyStatusDetails(RosterImportRecord record) {
    final total = record.rowCount != null
        ? ' · ${record.rowCount} total row(s)'
        : '';
    final failed = record.failedRowCount != null && record.failedRowCount! > 0
        ? ' · ${record.failedRowCount} row(s) not imported'
        : '';
    if (record.status == RosterImportHistoryStatus.pending) {
      final rowsNote = record.rowCount != null
          ? ' File had ${record.rowCount} row(s).'
          : '';
      return 'Import outcome requires verification.$rowsNote Some records may '
          'already have been saved; check the roster and do not blindly '
          're-upload the same file.';
    }
    if (record.status == RosterImportHistoryStatus.partial &&
        record.failureCode == 'finalization-failed') {
      final rowsNote = record.rowCount != null
          ? ' File had ${record.rowCount} row(s).'
          : '';
      return 'Import outcome requires verification.$rowsNote$failed '
          'Recorded before finalization failed: ${_countsLine(record.counts)}. '
          'Check saved roster records and do not blindly re-upload the same file.';
    }
    if (record.status == RosterImportHistoryStatus.partial) {
      return '${_countsLine(record.counts)}$total$failed\n'
          '${_historyFailureMessage(record.failureCode)}';
    }
    if (record.status == RosterImportHistoryStatus.unknown) {
      return '${_countsLine(record.counts)}$total · Final import status unavailable.';
    }
    return '${_countsLine(record.counts)}$total';
  }

  Widget _historyTab() {
    final list = _imports;
    if (list == null) return _loading();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_importsError != null) _error(_importsError!),
        if (list.isEmpty && _importsError == null)
          const Text('No imports yet.'),
        for (final i in list) _historyCard(i),
      ],
    );
  }

  Widget _historyCard(RosterImportRecord record) {
    final style = _historyStatusStyle(record);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (record.fileName.startsWith('manual_bulk_entry_')) ...[
                  const Icon(
                    Icons.edit_note_rounded,
                    size: 17,
                    color: AdminColors.muted,
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    record.fileName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: style.bg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: style.fg.withValues(alpha: 0.25)),
                  ),
                  child: Text(
                    style.label,
                    style: TextStyle(
                      color: style.fg,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(_historyDetails(record)),
            const SizedBox(height: 4),
            Text(
              '${record.importedByName} · ${_shortDate(record.importedAt)}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  // ===================================================================
  // Credential Request Log tab (view-only activity log)
  // ===================================================================

  Future<void> _loadCredentialLogs() async {
    setState(() => _credentialLogsError = null);
    try {
      final list = await _repo.listCredentialRequestLogs();
      if (mounted) setState(() => _credentialLogs = list);
    } catch (e) {
      if (mounted) {
        setState(() {
          _credentialLogs ??= const [];
          _credentialLogsError = _errorText(e);
        });
      }
    }
  }

  ({String label, RosterBadgeTone tone}) _credentialLogStatus(String state) =>
      switch (state) {
        'completed' => (label: 'Password Set', tone: RosterBadgeTone.green),
        'issued' => (label: 'Credentials Sent', tone: RosterBadgeTone.blue),
        'send-failed' => (label: 'Email Failed', tone: RosterBadgeTone.red),
        _ => (label: 'In Progress', tone: RosterBadgeTone.amber),
      };

  Widget _credentialRequestLogTab() {
    final list = _credentialLogs;
    if (list == null) return _loading();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'View-only activity log monitoring students who requested their '
          'login credentials on the mobile app.',
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _loadCredentialLogs,
            icon: const Icon(Icons.refresh),
            label: const Text('Refresh'),
          ),
        ),
        if (_credentialLogsError != null) _error(_credentialLogsError!),
        if (list.isEmpty && _credentialLogsError == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'No student login credential requests have been recorded yet.',
            ),
          ),
        for (final log in list) _credentialLogCard(log),
      ],
    );
  }

  Widget _credentialLogCard(StudentCredentialRequestLog log) {
    final status = _credentialLogStatus(log.state);
    final programParts = [
      if (log.college.isNotEmpty) log.college,
      if (log.course.isNotEmpty) log.course,
      if (log.yearLevel.isNotEmpty) log.yearLevel,
    ];
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${log.name} · ${log.studentNo}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                RosterSemanticPill(
                  label: status.label,
                  tone: status.tone,
                  compact: true,
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (programParts.isNotEmpty) Text(programParts.join(' · ')),
            if (log.email.isNotEmpty) Text('Email: ${log.email}'),
            const SizedBox(height: 4),
            Text(
              [
                if (log.requestedAt != null)
                  'Requested: ${_shortDate(log.requestedAt!)}',
                if (log.completedAt != null)
                  'Password set: ${_shortDate(log.completedAt!)}',
                if (log.issuedCount > 1) 'Requests in 24h: ${log.issuedCount}',
              ].join(' · '),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
// Dialogs
// =====================================================================

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.body,
    required this.confirmLabel,
  });
  final String title;
  final String body;
  final String confirmLabel;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.body),
        const SizedBox(height: 12),
        TextField(
          controller: _controller,
          maxLength: 500,
          maxLines: 3,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Reason'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _controller.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _controller.text.trim()),
        child: Text(widget.confirmLabel),
      ),
    ],
  );
}

class _EditRecordDialog extends StatefulWidget {
  const _EditRecordDialog({
    required this.studentNo,
    required this.name,
    required this.college,
    required this.course,
    required this.yearLevel,
  });
  final String studentNo;
  final String name;
  final String college;
  final String course;
  final String yearLevel;

  @override
  State<_EditRecordDialog> createState() => _EditRecordDialogState();
}

class _EditRecordDialogState extends State<_EditRecordDialog> {
  final _surname = TextEditingController();
  final _first = TextEditingController();
  final _middle = TextEditingController();
  final _dob = TextEditingController();
  late final _college = TextEditingController(text: widget.college);
  late final _course = TextEditingController(text: widget.course);
  late String _year = _yearLevels.contains(widget.yearLevel)
      ? widget.yearLevel
      : '';
  String? _error;

  @override
  void dispose() {
    for (final c in [_surname, _first, _middle, _dob, _college, _course]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final fields = <String, String>{};
    void put(String key, String value) {
      if (value.trim().isNotEmpty) fields[key] = value.trim();
    }

    put('surname', _surname.text);
    put('firstName', _first.text);
    put('middleName', _middle.text);
    if (_dob.text.trim().isNotEmpty) {
      final key = parseRosterDate(_dob.text);
      if (key == null) {
        setState(() => _error = 'Enter the date as MM/DD/YYYY.');
        return;
      }
      fields['dateOfBirth'] = key;
    }
    put('college', _college.text);
    put('course', _course.text);
    if (_year.isNotEmpty && _year != widget.yearLevel) {
      fields['yearLevel'] = _year;
    }
    Navigator.pop(context, fields);
  }

  Widget _field(TextEditingController c, String label, {String? hint}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          decoration: InputDecoration(labelText: label, hintText: hint),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Edit ${widget.studentNo}'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.name}\nLeave a field blank to keep its current value.',
            ),
            const SizedBox(height: 12),
            _field(_surname, 'Surname'),
            _field(_first, 'First name'),
            _field(_middle, 'Middle name'),
            _field(_dob, 'Date of birth', hint: 'MM/DD/YYYY'),
            _field(_college, 'College'),
            _field(_course, 'Course'),
            DropdownButtonFormField<String>(
              initialValue: _year,
              decoration: const InputDecoration(labelText: 'Year level'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Keep current')),
                for (final y in _yearLevels)
                  DropdownMenuItem(value: y, child: Text(y)),
              ],
              onChanged: (v) => setState(() => _year = v ?? ''),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AdminColors.danger),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}

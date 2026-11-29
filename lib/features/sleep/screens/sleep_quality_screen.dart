import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/auth_provider.dart';
import '../../../providers/sleep_provider.dart';
import '../../../routes/route_names.dart';
import '../models/sleep_models.dart';
import '../widgets/sleep_calendar_view.dart';
import '../widgets/sleep_goals_view.dart';
import '../widgets/sleep_quick_log_card.dart';
import '../widgets/sleep_trends_view.dart';
import '../widgets/sleep_widgets.dart';

class SleepQualityScreen extends StatefulWidget {
  const SleepQualityScreen({super.key});

  @override
  State<SleepQualityScreen> createState() => _SleepQualityScreenState();
}

class _SleepQualityScreenState extends State<SleepQualityScreen> {
  String? _userId;
  bool _requested = false;
  bool _consentScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.read<AuthProvider>();
    _userId ??= auth.userId ?? auth.hydrateCurrentUser();
    if (_userId == null || _requested) return;
    _requested = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await context.read<SleepProvider>().load(_userId!);
      if (mounted) _scheduleConsent();
    });
  }

  void _scheduleConsent() {
    final provider = context.read<SleepProvider>();
    if (!provider.needsConsent || _consentScheduled) return;
    _consentScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _showConsent());
  }

  Future<void> _showConsent() async {
    if (!mounted || _userId == null) return;
    final choice = await showDialog<SleepConsentChoice>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Choose where your diary is stored'),
        content: const Text(
          'Sleep entries are private wellness notes. You can keep them encrypted on this device, or securely sync them to your account across devices. You can change this later.',
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(context, SleepConsentChoice.localOnly),
            child: const Text('Keep on this device'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, SleepConsentChoice.cloud),
            icon: const Icon(Icons.cloud_done_outlined),
            label: const Text('Sync across devices'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    await context.read<SleepProvider>().chooseStorage(_userId!, choice);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SleepProvider>();
    if (_userId == null) {
      return const Scaffold(
        body: Center(child: Text('Please sign in to use the sleep diary.')),
      );
    }
    if (provider.isLoading && provider.entries.isEmpty) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (provider.needsConsent) _scheduleConsent();
    final recent = provider.entries.take(7).toList();

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: SleepPalette.background,
        appBar: AppBar(
          title: const Text('Sleep Quality'),
          backgroundColor: SleepPalette.sun,
          foregroundColor: Colors.black,
          bottom: const TabBar(
            // Scrolls instead of clipping labels on small phones / large text.
            isScrollable: true,
            tabAlignment: TabAlignment.center,
            labelColor: Colors.black,
            indicatorColor: Colors.black,
            tabs: [
              Tab(text: 'Today'),
              Tab(text: 'Trends'),
              Tab(text: 'Goals'),
              Tab(text: 'Calendar'),
            ],
          ),
          actions: [
            PopupMenuButton<String>(
              tooltip: 'Sleep diary settings',
              onSelected: _handleMenu,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: provider.cloudEnabled ? 'revoke' : 'cloud',
                  child: Text(
                    provider.cloudEnabled
                        ? 'Keep on device only'
                        : 'Enable cloud sync',
                  ),
                ),
                if (provider.syncState == SleepSyncState.pending ||
                    provider.syncState == SleepSyncState.error)
                  const PopupMenuItem(
                    value: 'retry',
                    child: Text('Retry cloud sync'),
                  ),
                if (provider.entries.isNotEmpty)
                  const PopupMenuItem(
                    value: 'delete_all',
                    child: Text('Delete all entries'),
                  ),
              ],
            ),
          ],
        ),
        body: TabBarView(
          children: [
            RefreshIndicator(
              onRefresh: () => provider.load(_userId!, force: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [
                  _PrivacyBanner(
                    provider: provider,
                    onRetry: () => provider.retrySync(_userId!),
                  ),
                  if (provider.errorMessage != null) ...[
                    const SizedBox(height: 10),
                    SleepMessageCard(
                      message: provider.errorMessage!,
                      error: true,
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (!provider.needsConsent)
                    SleepQuickLogCard(
                      // Rebuild with fresh usual times after each save.
                      key: ValueKey(provider.entries.length),
                      userId: _userId!,
                      entries: provider.entries,
                      saving: provider.isSaving,
                      onSave: provider.save,
                      onDetails: (entry) => _openForm(entry),
                    ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Recent nights', style: SleepText.section),
                      ),
                      Text('${provider.entries.length} total'),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (recent.isEmpty)
                    const SleepMessageCard(
                      message:
                          'Log last night above to begin seeing your own wellness patterns.',
                    )
                  else
                    for (final entry in recent)
                      _EntryCard(
                        entry: entry,
                        onEdit: () => _openForm(entry),
                        onDelete: () => _deleteEntry(entry),
                      ),
                  const SizedBox(height: 22),
                  const _SafetyCard(),
                ],
              ),
            ),
            SleepTrendsView(
              entries: provider.entries,
              goals: provider.goals,
              summaryFor: (days) => provider.summary(days),
              progressFor: (days) => provider.goalProgress(days: days),
              observations: provider.observations(),
            ),
            SleepGoalsView(
              goals: provider.goals,
              progress: provider.goalProgress(),
              onChanged: (goals) => provider.saveGoals(_userId!, goals),
            ),
            SleepCalendarView(
              entries: provider.entries,
              onOpenEntry: (entry) => _openForm(entry),
              onLogDate: (date) => _openForm(null, date),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleMenu(String value) async {
    final provider = context.read<SleepProvider>();
    if (value == 'cloud') {
      await provider.chooseStorage(_userId!, SleepConsentChoice.cloud);
    } else if (value == 'retry') {
      await provider.retrySync(_userId!);
    } else if (value == 'revoke') {
      final confirmed = await _confirm(
        'Stop cloud sync?',
        'Cloud copies will be deleted. Your encrypted diary will remain on this device.',
      );
      if (confirmed) await provider.revokeCloud(_userId!);
    } else if (value == 'delete_all') {
      final confirmed = await _confirm(
        'Delete every sleep entry?',
        'This permanently removes ${provider.cloudEnabled ? 'both local and cloud copies' : 'the local diary'}.',
      );
      if (confirmed) await provider.deleteAll(_userId!);
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _openForm([SleepEntry? entry, DateTime? wakeDate]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SleepEntryFormScreen(
          userId: _userId!,
          entry: entry,
          initialWakeDate: wakeDate,
        ),
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Sleep entry saved.')));
    }
  }

  Future<void> _deleteEntry(SleepEntry entry) async {
    if (!await _confirm(
      'Delete this entry?',
      'This removes the sleep entry for ${_formatDate(entry.wakeDateKey)}.',
    )) {
      return;
    }
    if (mounted) {
      await context.read<SleepProvider>().deleteEntry(
        _userId!,
        entry.wakeDateKey,
      );
    }
  }
}

class SleepEntryFormScreen extends StatefulWidget {
  const SleepEntryFormScreen({
    super.key,
    required this.userId,
    this.entry,
    this.initialWakeDate,
  });
  final String userId;
  final SleepEntry? entry;

  /// Wake date for a new entry started from the calendar.
  final DateTime? initialWakeDate;

  @override
  State<SleepEntryFormScreen> createState() => _SleepEntryFormScreenState();
}

class _SleepEntryFormScreenState extends State<SleepEntryFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late DateTime _wakeDate;
  late TimeOfDay _attempted;
  late TimeOfDay _onset;
  late TimeOfDay _finalWake;
  late TimeOfDay _outOfBed;
  late final TextEditingController _awakenings;
  late final TextEditingController _awakeMinutes;
  late final TextEditingController _napCount;
  late final TextEditingController _napMinutes;
  int _restfulness = 3;
  int _sleepiness = 3;
  int _quality = 3;
  final Set<String> _contributors = {};
  final Set<String> _concerns = {};
  String? _chronologyError;

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    _wakeDate = entry == null
        ? widget.initialWakeDate ?? SleepCalculator.manilaDate(DateTime.now())
        : SleepEntry.dateFromWakeKey(entry.wakeDateKey);
    _attempted = _time(
      entry?.attemptedSleepAt,
      const TimeOfDay(hour: 23, minute: 0),
    );
    _onset = _time(entry?.sleepOnsetAt, const TimeOfDay(hour: 23, minute: 30));
    _finalWake = _time(entry?.finalWakeAt, const TimeOfDay(hour: 7, minute: 0));
    _outOfBed = _time(entry?.outOfBedAt, const TimeOfDay(hour: 7, minute: 15));
    _awakenings = TextEditingController(text: '${entry?.awakeningCount ?? 0}');
    _awakeMinutes = TextEditingController(text: '${entry?.awakeMinutes ?? 0}');
    _napCount = TextEditingController(text: '${entry?.napCount ?? 0}');
    _napMinutes = TextEditingController(text: '${entry?.napMinutes ?? 0}');
    _restfulness = entry?.restfulness ?? 3;
    _sleepiness = entry?.daytimeSleepiness ?? 3;
    _quality = entry?.perceivedQuality ?? 3;
    _contributors.addAll(entry?.contributorTags ?? const {});
    _concerns.addAll(entry?.concernTags ?? const {});
  }

  TimeOfDay _time(DateTime? value, TimeOfDay fallback) => value == null
      ? fallback
      : TimeOfDay(hour: value.hour, minute: value.minute);

  @override
  void dispose() {
    _awakenings.dispose();
    _awakeMinutes.dispose();
    _napCount.dispose();
    _napMinutes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final saving = context.watch<SleepProvider>().isSaving;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.entry == null ? 'Log sleep' : 'Edit sleep'),
        backgroundColor: const Color(0xFFFFC414),
        foregroundColor: Colors.black,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('When did you sleep?', style: SleepText.section),
            const SizedBox(height: 6),
            const Text('Times are anchored to your Asia/Manila wake date.'),
            const SizedBox(height: 12),
            ListTile(
              tileColor: const Color(0xFFFFF7D5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              leading: const Icon(Icons.calendar_today_outlined),
              title: const Text('Wake date'),
              subtitle: Text(_dateLabel(_wakeDate)),
              onTap: _pickDate,
            ),
            const SizedBox(height: 10),
            _TimeRow(
              label: 'Attempted sleep',
              value: _attempted,
              onTap: () => _pickTime('attempted'),
            ),
            _TimeRow(
              label: 'Estimated sleep onset',
              value: _onset,
              onTap: () => _pickTime('onset'),
            ),
            _TimeRow(
              label: 'Final wake time',
              value: _finalWake,
              onTap: () => _pickTime('wake'),
            ),
            _TimeRow(
              label: 'Out of bed',
              value: _outOfBed,
              onTap: () => _pickTime('out'),
            ),
            if (_chronologyError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _chronologyError!,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            const SizedBox(height: 22),
            const Text('Night awakenings', style: SleepText.section),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _NumberField(
                    controller: _awakenings,
                    label: 'Number of awakenings',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _NumberField(
                    controller: _awakeMinutes,
                    label: 'Total awake minutes',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            const Text('Naps (optional)', style: SleepText.section),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _NumberField(
                    controller: _napCount,
                    label: 'Number of naps',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _NumberField(
                    controller: _napMinutes,
                    label: 'Total nap minutes',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            _RatingField(
              label: 'Morning restfulness',
              value: _restfulness,
              low: 'Not rested',
              high: 'Very rested',
              onChanged: (v) => setState(() => _restfulness = v),
            ),
            _RatingField(
              label: 'Daytime sleepiness',
              value: _sleepiness,
              low: 'Not sleepy',
              high: 'Very sleepy',
              onChanged: (v) => setState(() => _sleepiness = v),
            ),
            _RatingField(
              label: 'Perceived sleep quality',
              value: _quality,
              low: 'Very poor',
              high: 'Very good',
              onChanged: (v) => setState(() => _quality = v),
            ),
            const SizedBox(height: 14),
            const Text(
              'What may have contributed? (optional)',
              style: SleepText.section,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: SleepTags.contributors.entries
                  .where((entry) => entry.key != 'naps')
                  .map(
                    (entry) => FilterChip(
                      label: Text(entry.value),
                      selected: _contributors.contains(entry.key),
                      onSelected: (selected) => setState(
                        () => selected
                            ? _contributors.add(entry.key)
                            : _contributors.remove(entry.key),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 22),
            const Text('Safety check (optional)', style: SleepText.section),
            const SizedBox(height: 4),
            const Text(
              'Select only what you noticed. Do not add medication details or private crisis disclosures here.',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: SleepTags.concerns.entries
                  .map(
                    (entry) => FilterChip(
                      label: Text(entry.value),
                      selected: _concerns.contains(entry.key),
                      onSelected: (selected) => setState(
                        () => selected
                            ? _concerns.add(entry.key)
                            : _concerns.remove(entry.key),
                      ),
                    ),
                  )
                  .toList(),
            ),
            if (_concerns.isNotEmpty) ...[
              const SizedBox(height: 10),
              SleepMessageCard(
                error: true,
                message: _concerns.contains('dangerous_sleepiness')
                    ? 'Avoid driving or unsafe activities while dangerously sleepy. Consider prompt professional support.'
                    : 'These concerns are worth discussing with a healthcare professional or PACC support.',
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () =>
                      Navigator.pushNamed(context, RouteNames.services),
                  icon: const Icon(Icons.health_and_safety_outlined),
                  label: const Text('View support services'),
                ),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: saving ? null : _save,
              icon: saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(
                widget.entry == null ? 'Save sleep entry' : 'Save changes',
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: const Color(0xFF2F6B5F),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final today = SleepCalculator.manilaDate(DateTime.now());
    final value = await showDatePicker(
      context: context,
      initialDate: _wakeDate.isAfter(today) ? today : _wakeDate,
      firstDate: DateTime(2000),
      lastDate: today,
    );
    if (value != null) setState(() => _wakeDate = value);
  }

  Future<void> _pickTime(String field) async {
    final current = switch (field) {
      'attempted' => _attempted,
      'onset' => _onset,
      'wake' => _finalWake,
      _ => _outOfBed,
    };
    final value = await showTimePicker(context: context, initialTime: current);
    if (value == null) return;
    setState(() {
      switch (field) {
        case 'attempted':
          _attempted = value;
        case 'onset':
          _onset = value;
        case 'wake':
          _finalWake = value;
        default:
          _outOfBed = value;
      }
      _chronologyError = null;
    });
  }

  int _minutes(TimeOfDay value) => value.hour * 60 + value.minute;

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final times = SleepCalculator.composeTimes(
      wakeDate: _wakeDate,
      attemptedMinutes: _minutes(_attempted),
      onsetMinutes: _minutes(_onset),
      finalWakeMinutes: _minutes(_finalWake),
      outOfBedMinutes: _minutes(_outOfBed),
    );
    if (times == null) {
      setState(
        () => _chronologyError =
            'These times cannot form a chronological sleep period of 24 hours or less.',
      );
      return;
    }
    final awakenings = int.parse(_awakenings.text);
    final awakeMinutes = awakenings == 0 ? 0 : int.parse(_awakeMinutes.text);
    if (awakenings > 0 && awakeMinutes <= 0) {
      setState(
        () => _chronologyError =
            'Add total awake minutes when awakenings are greater than zero.',
      );
      return;
    }
    final now = DateTime.now();
    final key = SleepEntry.wakeKey(_wakeDate);
    final entry = SleepEntry(
      id: SleepEntry.documentId(widget.userId, _wakeDate),
      userId: widget.userId,
      wakeDateKey: key,
      attemptedSleepAt: times[0],
      sleepOnsetAt: times[1],
      finalWakeAt: times[2],
      outOfBedAt: times[3],
      awakeningCount: awakenings,
      awakeMinutes: awakeMinutes,
      napCount: int.parse(_napCount.text),
      napMinutes: int.parse(_napMinutes.text),
      restfulness: _restfulness,
      daytimeSleepiness: _sleepiness,
      perceivedQuality: _quality,
      contributorTags: _contributors,
      concernTags: _concerns,
      createdAt: widget.entry?.createdAt ?? now,
      clientUpdatedAt: now,
    );
    final validation = SleepCalculator.validate(entry);
    if (validation != null) {
      setState(() => _chronologyError = validation);
      return;
    }
    final saved = await context.read<SleepProvider>().save(entry);
    if (saved && mounted) Navigator.pop(context, true);
  }
}

class _PrivacyBanner extends StatelessWidget {
  const _PrivacyBanner({required this.provider, required this.onRetry});
  final SleepProvider provider;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    final pending =
        provider.syncState == SleepSyncState.pending ||
        provider.syncState == SleepSyncState.error;
    return SleepCard(
      child: Row(
        children: [
          Icon(
            provider.cloudEnabled
                ? Icons.cloud_done_outlined
                : Icons.phonelink_lock_outlined,
            color: const Color(0xFF2F6B5F),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              provider.cloudEnabled
                  ? (pending
                        ? 'Saved locally · cloud sync pending'
                        : 'Encrypted locally · cloud sync on')
                  : 'Encrypted on this device only',
            ),
          ),
          if (pending)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.entry,
    required this.onEdit,
    required this.onDelete,
  });
  final SleepEntry entry;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context) {
    final measures = SleepCalculator.measures(entry);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SleepCard(
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFFFFE58A),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text(
                  '${entry.perceivedQuality}/5',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _formatDate(entry.wakeDateKey),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '${(measures.totalSleepMinutes / 60).toStringAsFixed(1)} h estimated · ${measures.efficiency.toStringAsFixed(0)}% efficiency',
                  ),
                  if (entry.concernTags.isNotEmpty)
                    const Text(
                      'Safety guidance available',
                      style: TextStyle(color: Colors.deepOrange),
                    ),
                ],
              ),
            ),
            IconButton(
              onPressed: onEdit,
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              onPressed: onDelete,
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }
}

class _SafetyCard extends StatelessWidget {
  const _SafetyCard();
  @override
  Widget build(BuildContext context) => SleepCard(
    color: const Color(0xFFFFE9E5),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('When to seek support', style: SleepText.section),
        const SizedBox(height: 6),
        const Text(
          'Talk with a healthcare professional about breathing pauses or gasping, loud snoring with tiredness, persistent or worsening problems, or severe daytime sleepiness. If sleepiness makes an activity unsafe, stop that activity and seek prompt help.',
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => Navigator.pushNamed(context, RouteNames.services),
          icon: const Icon(Icons.support_agent_outlined),
          label: const Text('Open PACC support services'),
        ),
      ],
    ),
  );
}

class _TimeRow extends StatelessWidget {
  const _TimeRow({
    required this.label,
    required this.value,
    required this.onTap,
  });
  final String label;
  final TimeOfDay value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    trailing: OutlinedButton.icon(
      onPressed: onTap,
      icon: const Icon(Icons.schedule),
      label: Text(value.format(context)),
    ),
  );
}

class _NumberField extends StatelessWidget {
  const _NumberField({required this.controller, required this.label});
  final TextEditingController controller;
  final String label;
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    validator: (value) {
      final number = int.tryParse(value ?? '');
      if (number == null || number < 0) return 'Enter 0 or more';
      return null;
    },
  );
}

class _RatingField extends StatelessWidget {
  const _RatingField({
    required this.label,
    required this.value,
    required this.low,
    required this.high,
    required this.onChanged,
  });
  final String label;
  final int value;
  final String low;
  final String high;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label: $value/5',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        Slider(
          value: value.toDouble(),
          min: 1,
          max: 5,
          divisions: 4,
          label: '$value',
          onChanged: (v) => onChanged(v.round()),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text(low), Text(high)],
        ),
      ],
    ),
  );
}

String _formatDate(String key) =>
    sleepDateLabel(SleepEntry.dateFromWakeKey(key));
String _dateLabel(DateTime date) => sleepDateLabel(date);

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/appointment_model.dart';
import '../../../providers/appointment_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../repositories/appointment_repository.dart';
import '../widgets/appointment_details_sheet.dart';
import '../widgets/appointment_presentation.dart';

/// Dedicated screen for reviewing and accepting a counselor's post-session
/// follow-up offer. Reuses the existing [AppointmentProvider.createAppointment]
/// backend contract with `parentAppointmentId` so the offer transitions
/// atomically from `offered` to `booked` and links the new follow-up session.
class FollowUpOfferScreen extends StatefulWidget {
  const FollowUpOfferScreen({
    required this.appointment,
    super.key,
    DateTime Function()? nowProvider,
  }) : _nowProvider = nowProvider ?? DateTime.now;

  final AppointmentModel appointment;
  final DateTime Function() _nowProvider;

  @override
  State<FollowUpOfferScreen> createState() => _FollowUpOfferScreenState();
}

class _FollowUpOfferScreenState extends State<FollowUpOfferScreen> {
  late final TextEditingController _concernController;

  bool _checkingSuggestedSlot = false;
  bool _suggestedSlotAvailable = false;
  bool _suggestedSlotVerificationFailed = false;
  bool _choosingAlternative = false;
  bool _loadingAlternativeSlots = false;
  bool _accepted = false;

  AppointmentSlot? _suggestedSlot;
  AppointmentSlot? _selectedSlot;
  AppointmentSlot? _acceptedSlot;
  String? _acceptedAppointmentId;
  DateTime? _alternativeDate;
  List<AppointmentSlot> _alternativeSlots = const [];
  String? _suggestedSlotNotice;
  String? _alternativeSlotNotice;
  String? _submitError;
  String? _requestId;
  int _slotLookupSequence = 0;
  int? _checkedSuggestedMillis;

  DateTime _now() => widget._nowProvider();

  DateTime _toManilaWallClock(DateTime value) {
    final shifted = value.toUtc().add(const Duration(hours: 8));
    return DateTime(
      shifted.year,
      shifted.month,
      shifted.day,
      shifted.hour,
      shifted.minute,
      shifted.second,
    );
  }

  DateTime _manilaToday() {
    final manila = _toManilaWallClock(_now());
    return DateTime(manila.year, manila.month, manila.day);
  }

  DateTime _nextWeekday(DateTime date) {
    var candidate = date.add(const Duration(days: 1));
    while (candidate.weekday == DateTime.saturday ||
        candidate.weekday == DateTime.sunday) {
      candidate = candidate.add(const Duration(days: 1));
    }
    return candidate;
  }

  @override
  void initState() {
    super.initState();
    final initialConcern = widget.appointment.concern.trim();
    _concernController = TextEditingController(
      text: initialConcern.isNotEmpty
          ? initialConcern
          : 'Follow-up counseling session',
    );
    _initializeForOffer(widget.appointment, fromInitState: true);
  }

  @override
  void dispose() {
    _concernController.dispose();
    super.dispose();
  }

  void _initializeForOffer(
    AppointmentModel appointment, {
    bool fromInitState = false,
  }) {
    if (!appointment.hasAvailableFollowUpOffer) return;
    final suggestedAt = appointment.followUpSuggestedAt;
    if (suggestedAt == null) {
      _checkedSuggestedMillis = null;
      _checkingSuggestedSlot = false;
      _suggestedSlotAvailable = false;
      _choosingAlternative = true;
      return;
    }
    _checkedSuggestedMillis = suggestedAt.millisecondsSinceEpoch;
    if (!suggestedAt.isAfter(_now())) {
      _checkingSuggestedSlot = false;
      _suggestedSlotAvailable = false;
      _suggestedSlotVerificationFailed = false;
      _suggestedSlot = null;
      _selectedSlot = null;
      _choosingAlternative = true;
      _suggestedSlotNotice =
          'The suggested schedule has already passed. Choose another available date and time below to accept this follow-up.';
      return;
    }
    _checkingSuggestedSlot = true;
    _suggestedSlotAvailable = false;
    _suggestedSlotVerificationFailed = false;
    _suggestedSlotNotice = null;
    if (fromInitState) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _checkSuggestedSlot(appointment);
      });
    } else {
      _checkSuggestedSlot(appointment);
    }
  }

  Future<void> _checkSuggestedSlot(AppointmentModel appointment) async {
    final suggestedAt = appointment.followUpSuggestedAt;
    if (suggestedAt == null || !appointment.hasAvailableFollowUpOffer) return;
    final seq = ++_slotLookupSequence;
    if (!suggestedAt.isAfter(_now())) {
      if (!mounted) return;
      setState(() {
        _checkingSuggestedSlot = false;
        _suggestedSlotAvailable = false;
        _suggestedSlotVerificationFailed = false;
        _suggestedSlot = null;
        _selectedSlot = null;
        _choosingAlternative = true;
        _suggestedSlotNotice =
            'The suggested schedule has already passed. Choose another available date and time below to accept this follow-up.';
      });
      return;
    }

    setState(() {
      _checkingSuggestedSlot = true;
      _suggestedSlotVerificationFailed = false;
      _suggestedSlotNotice = null;
    });

    final provider = _readProviderOrNull<AppointmentProvider>(context);
    if (provider == null) {
      if (!mounted || seq != _slotLookupSequence) return;
      final fallback = AppointmentSlot(
        start: suggestedAt,
        label: _suggestedTimeLabel(appointment),
      );
      setState(() {
        _checkingSuggestedSlot = false;
        _suggestedSlot = fallback;
        _selectedSlot = fallback;
        _suggestedSlotAvailable = true;
        _choosingAlternative = false;
      });
      return;
    }

    final manila = _toManilaWallClock(suggestedAt);
    final manilaDate = DateTime(manila.year, manila.month, manila.day);
    final slots = await provider.getAvailableSlots(manilaDate);
    if (!mounted || seq != _slotLookupSequence) return;

    AppointmentSlot? matched;
    for (final slot in slots) {
      if (slot.start.millisecondsSinceEpoch ==
          suggestedAt.millisecondsSinceEpoch) {
        matched = slot;
        break;
      }
    }

    if (matched != null) {
      setState(() {
        _checkingSuggestedSlot = false;
        _suggestedSlot = matched;
        _selectedSlot = _choosingAlternative ? _selectedSlot : matched;
        _suggestedSlotAvailable = true;
        _suggestedSlotVerificationFailed = false;
        _suggestedSlotNotice = null;
      });
      return;
    }

    if (provider.errorMessage != null) {
      setState(() {
        _checkingSuggestedSlot = false;
        _suggestedSlotAvailable = false;
        _suggestedSlotVerificationFailed = true;
        _suggestedSlotNotice =
            provider.slotAvailabilityMessage ??
            'Unable to verify schedule availability right now. Tap retry or choose another date.';
      });
      return;
    }

    setState(() {
      _checkingSuggestedSlot = false;
      _suggestedSlot = null;
      if (!_choosingAlternative) _selectedSlot = null;
      _suggestedSlotAvailable = false;
      _suggestedSlotVerificationFailed = false;
      _choosingAlternative = true;
      _suggestedSlotNotice =
          'The counselor\'s suggested schedule is no longer available. Choose another available date and time below to accept this follow-up.';
    });
  }

  Future<void> _pickAlternativeDate() async {
    final today = _manilaToday();
    final initial = _alternativeDate != null && !_alternativeDate!.isBefore(today)
        ? _alternativeDate!
        : _nextWeekday(today);
    final picked = await showDatePicker(
      context: context,
      helpText: 'Follow-up date (PHT)',
      initialDate: initial,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    await _loadAlternativeSlots(picked);
  }

  Future<void> _loadAlternativeSlots(DateTime date) async {
    final seq = ++_slotLookupSequence;
    setState(() {
      _alternativeDate = date;
      _alternativeSlots = const [];
      _selectedSlot = null;
      _requestId = null;
      _submitError = null;
      _alternativeSlotNotice = null;
      _loadingAlternativeSlots = true;
    });
    final provider = _readProviderOrNull<AppointmentProvider>(context);
    final slots = await provider?.getAvailableSlots(date) ?? const [];
    if (!mounted || seq != _slotLookupSequence) return;
    setState(() {
      _alternativeSlots = slots;
      _loadingAlternativeSlots = false;
      _alternativeSlotNotice = slots.isEmpty
          ? (provider?.slotAvailabilityMessage ??
                'No appointment times are available for this date. Please choose another date.')
          : null;
    });
  }

  void _useSuggestedSchedule() {
    if (_suggestedSlot == null) return;
    setState(() {
      _choosingAlternative = false;
      _selectedSlot = _suggestedSlot;
      _requestId = null;
      _submitError = null;
    });
  }

  void _switchToAlternativePicker() {
    setState(() {
      _choosingAlternative = true;
      _selectedSlot = null;
      _requestId = null;
      _submitError = null;
    });
  }

  Future<void> _acceptFollowUp(AppointmentModel current) async {
    final slot = _selectedSlot;
    if (slot == null) return;
    final provider = _readProviderOrNull<AppointmentProvider>(context);
    if (provider == null || provider.isSaving) return;

    final auth = _readProviderOrNull<AuthProvider>(context);
    if (auth != null && auth.authenticatedUserId != current.userId) {
      setState(() {
        _submitError = 'This follow-up offer is unavailable for the current account.';
      });
      return;
    }

    final concern = _concernController.text.trim().isNotEmpty
        ? _concernController.text.trim()
        : (current.concern.trim().isNotEmpty
              ? current.concern.trim()
              : 'Follow-up counseling session');

    final followUpAppointment = AppointmentModel(
      id: '',
      userId: current.userId,
      fullName: current.fullName,
      age: current.age,
      address: current.address,
      contactNumber: current.contactNumber,
      email: current.email,
      facebook: current.facebook,
      sex: current.sex,
      course: current.course,
      yearLevel: current.yearLevel,
      preferredContactMethod: current.preferredContactMethod.trim().isNotEmpty
          ? current.preferredContactMethod.trim()
          : 'Email',
      therapyBefore: current.therapyBefore,
      concern: concern,
      bestTime: current.bestTime,
      scheduledAt: slot.start,
      scheduledTime: slot.label,
      location: current.location.trim().isNotEmpty
          ? current.location.trim()
          : 'PACC Office, 2nd Floor, Main Building',
      status: AppointmentStatus.requested.value,
      createdAt: _now(),
      department: current.department,
      academicYearId: current.academicYearId,
      parentAppointmentId: current.id,
    );

    _requestId ??=
        'followup_${_now().microsecondsSinceEpoch.toRadixString(36)}';
    setState(() => _submitError = null);

    final ok = await provider.createAppointment(
      followUpAppointment,
      requestId: _requestId,
    );
    if (!mounted) return;
    if (auth != null && auth.authenticatedUserId != current.userId) return;

    if (!ok) {
      final message =
          provider.errorMessage ??
          'Unable to accept this follow-up right now. Please try again.';
      final lower = message.toLowerCase();
      final slotTaken =
          lower.contains('no longer available') ||
          lower.contains('another schedule') ||
          lower.contains('unavailable');
      setState(() {
        _submitError = message;
        if (slotTaken) {
          _choosingAlternative = true;
          _suggestedSlotAvailable = false;
          _selectedSlot = null;
          _requestId = null;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
      return;
    }

    final created = provider.appointments
        .where((item) => item.parentAppointmentId == current.id)
        .firstOrNull;
    setState(() {
      _accepted = true;
      _acceptedSlot = slot;
      _acceptedAppointmentId = created?.id;
      _submitError = null;
    });
  }

  AppointmentModel? _findLinkedFollowUp(
    AppointmentModel current,
    List<AppointmentModel> appointments,
  ) {
    final targetId =
        (_acceptedAppointmentId ?? current.followUpAppointmentId ?? '').trim();
    if (targetId.isNotEmpty) {
      final byId = appointments.where((item) => item.id == targetId).firstOrNull;
      if (byId != null) return byId;
    }
    return appointments
        .where((item) => item.parentAppointmentId == current.id)
        .firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final auth = _watchProviderOrNull<AuthProvider>(context);
    if (auth != null && auth.authenticatedUserId != widget.appointment.userId) {
      return Scaffold(
        backgroundColor: AppointmentVisuals.background,
        body: SafeArea(
          child: Column(
            children: [
              AppointmentPageHeader(
                title: 'Follow-up offer',
                subtitle: 'Your counseling follow-up',
                onBack: () => Navigator.of(context).pop(),
              ),
              const Expanded(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'This follow-up offer is unavailable for the current account.',
                      textAlign: TextAlign.center,
                      style: AppointmentVisuals.body,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final provider = _watchProviderOrNull<AppointmentProvider>(context);
    final allAppointments = provider?.appointments ?? const <AppointmentModel>[];
    final latestMatch = allAppointments
        .where(
          (item) =>
              item.id == widget.appointment.id &&
              item.userId == widget.appointment.userId,
        )
        .firstOrNull;
    final current = latestMatch ?? widget.appointment;

    // If the counselor updated the suggested schedule live while this screen is
    // open, re-verify the new suggested slot automatically.
    final liveSuggestedMillis =
        current.followUpSuggestedAt?.millisecondsSinceEpoch;
    if (!_accepted &&
        !_choosingAlternative &&
        current.hasAvailableFollowUpOffer &&
        liveSuggestedMillis != null &&
        liveSuggestedMillis != _checkedSuggestedMillis) {
      _checkedSuggestedMillis = liveSuggestedMillis;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _checkSuggestedSlot(current);
      });
    }

    final linkedFollowUp = _findLinkedFollowUp(current, allAppointments);
    final isBookedOrAccepted =
        _accepted ||
        current.followUpStatus.trim().toLowerCase() == 'booked' ||
        (current.followUpAppointmentId ?? '').trim().isNotEmpty;
    final hasOtherActiveAppointment =
        !isBookedOrAccepted &&
        allAppointments.any((item) => item.isActive);
    final isSaving = provider?.isSaving ?? false;

    return PopScope(
      canPop: !isSaving,
      child: RepaintBoundary(
        key: const ValueKey('follow-up-offer-page'),
        child: Scaffold(
          backgroundColor: AppointmentVisuals.background,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                AppointmentPageHeader(
                  title: _accepted
                      ? 'Follow-up accepted'
                      : isBookedOrAccepted
                      ? 'Follow-up session'
                      : 'Follow-up session offer',
                  subtitle: _accepted
                      ? 'Your follow-up booking has been sent to PACC.'
                      : isBookedOrAccepted
                      ? 'You have already accepted this follow-up offer.'
                      : 'Review and accept your counselor\'s recommended session.',
                  onBack: isSaving
                      ? null
                      : () => Navigator.of(context).pop(_accepted),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
                        child: _accepted
                            ? _buildAcceptedView(current, linkedFollowUp)
                            : isBookedOrAccepted
                            ? _buildAlreadyAcceptedView(current, linkedFollowUp)
                            : !current.hasAvailableFollowUpOffer
                            ? _buildUnavailableOfferView(current)
                            : _buildOfferReviewView(
                                current: current,
                                hasOtherActiveAppointment:
                                    hasOtherActiveAppointment,
                                isSaving: isSaving,
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: _buildBottomBar(
            current: current,
            linkedFollowUp: linkedFollowUp,
            isBookedOrAccepted: isBookedOrAccepted,
            hasOtherActiveAppointment: hasOtherActiveAppointment,
            isSaving: isSaving,
          ),
        ),
      ),
    );
  }

  Widget _buildOfferReviewView({
    required AppointmentModel current,
    required bool hasOtherActiveAppointment,
    required bool isSaving,
  }) {
    final counselor = _counselorLabel(current);
    final location = current.location.trim().isNotEmpty
        ? current.location.trim()
        : 'PACC Office, 2nd Floor, Main Building';
    final offerMessage = (current.followUpMessage ?? '').trim();
    final suggestedAt = current.followUpSuggestedAt;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          key: const ValueKey('follow-up-offer-summary-card'),
          padding: const EdgeInsets.all(20),
          decoration: AppointmentVisuals.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'COUNSELOR FOLLOW-UP OFFER',
                    style: TextStyle(
                      color: Color(0xFFA17720),
                      fontSize: 10,
                      letterSpacing: 1.1,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  _OfferStatusChip(
                    label: 'Response needed',
                    background: const Color(0xFFFFF3D7),
                    foreground: const Color(0xFF91600B),
                    icon: Icons.event_repeat_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'Follow-up Counseling Session',
                style: AppointmentVisuals.title,
              ),
              if (offerMessage.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F8F5),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFD8E9E1)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Message from your counselor',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppointmentVisuals.teal,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        offerMessage,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.45,
                          color: AppointmentVisuals.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              AppointmentDetailRow(
                icon: Icons.person_outline,
                label: 'Counselor',
                value: counselor,
              ),
              AppointmentDetailRow(
                icon: Icons.place_outlined,
                label: 'Location',
                value: location,
              ),
              AppointmentDetailRow(
                icon: Icons.history,
                label: 'Previous completed session',
                value:
                    '${_formatWeekdayDate(_toManilaWallClock(current.scheduledAt))} · ${current.scheduledTime} PHT',
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (hasOtherActiveAppointment) ...[
          _NoticeBox(
            icon: Icons.info_outline,
            background: const Color(0xFFFFF9EA),
            border: const Color(0xFFF3DEAA),
            foreground: const Color(0xFF91600B),
            message:
                'You already have an active appointment. Please complete or cancel your current appointment before accepting this follow-up.',
          ),
          const SizedBox(height: 20),
        ],
        Container(
          key: const ValueKey('follow-up-schedule-card'),
          padding: const EdgeInsets.all(20),
          decoration: AppointmentVisuals.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Follow-up schedule',
                style: AppointmentVisuals.section,
              ),
              const SizedBox(height: 6),
              const Text(
                'Confirm your preferred date and time to accept this follow-up session.',
                style: AppointmentVisuals.body,
              ),
              if (suggestedAt != null) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _suggestedSlotAvailable && !_choosingAlternative
                        ? AppointmentVisuals.confirmedSurface
                        : const Color(0xFFF8F9F7),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _suggestedSlotAvailable && !_choosingAlternative
                          ? AppointmentVisuals.teal.withValues(alpha: 0.35)
                          : AppointmentVisuals.line,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text(
                            'COUNSELOR\'S SUGGESTED SCHEDULE',
                            style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 0.9,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF60747B),
                            ),
                          ),
                          if (_suggestedSlotAvailable && !_choosingAlternative)
                            _OfferStatusChip(
                              label: 'Available',
                              background: Colors.white,
                              foreground: AppointmentVisuals.confirmedInk,
                              icon: Icons.check_circle_outline,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _formatWeekdayDate(_toManilaWallClock(suggestedAt)),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppointmentVisuals.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_suggestedTimeLabel(current)} · Philippine Time (PHT)',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppointmentVisuals.muted,
                        ),
                      ),
                      if (_checkingSuggestedSlot) ...[
                        const SizedBox(height: 12),
                        const Row(
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Checking suggested schedule availability…',
                                style: AppointmentVisuals.body,
                              ),
                            ),
                          ],
                        ),
                      ] else if (_suggestedSlotVerificationFailed) ...[
                        const SizedBox(height: 10),
                        Text(
                          _suggestedSlotNotice ??
                              'Unable to verify availability right now.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: isSaving
                                  ? null
                                  : () => _checkSuggestedSlot(current),
                              icon: const Icon(Icons.refresh, size: 17),
                              label: const Text('Retry check'),
                            ),
                            TextButton(
                              onPressed:
                                  isSaving ? null : _switchToAlternativePicker,
                              child: const Text('Choose another date & time'),
                            ),
                          ],
                        ),
                      ] else if (_suggestedSlotAvailable &&
                          !_choosingAlternative) ...[
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            key: const ValueKey('choose-different-schedule'),
                            onPressed:
                                isSaving ? null : _switchToAlternativePicker,
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 8,
                              ),
                              minimumSize: const Size(48, 48),
                            ),
                            icon: const Icon(Icons.edit_calendar_outlined, size: 18),
                            label: const Text('Choose a different date & time'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (_suggestedSlotNotice != null &&
                  !_suggestedSlotVerificationFailed) ...[
                const SizedBox(height: 12),
                _NoticeBox(
                  icon: Icons.event_busy_outlined,
                  background: const Color(0xFFFFF9EA),
                  border: const Color(0xFFF3DEAA),
                  foreground: const Color(0xFF91600B),
                  message: _suggestedSlotNotice!,
                ),
              ],
              if (_choosingAlternative) ...[
                const SizedBox(height: 16),
                if (_suggestedSlotAvailable && _suggestedSlot != null) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const ValueKey('use-suggested-schedule'),
                      onPressed: isSaving ? null : _useSuggestedSchedule,
                      icon: const Icon(Icons.undo_rounded, size: 18),
                      label: const Text('Use counselor\'s suggested schedule'),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const ValueKey('follow-up-pick-date'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: isSaving || _loadingAlternativeSlots
                        ? null
                        : _pickAlternativeDate,
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text(
                      _alternativeDate == null
                          ? 'Choose a date'
                          : _formatWeekdayDate(_alternativeDate!),
                    ),
                  ),
                ),
                if (_loadingAlternativeSlots)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (_alternativeSlots.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Available times (PHT)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppointmentVisuals.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _alternativeSlots.map((slot) {
                      final isSelected =
                          _selectedSlot?.start.millisecondsSinceEpoch ==
                          slot.start.millisecondsSinceEpoch;
                      return ChoiceChip(
                        key: ValueKey(
                          'follow-up-slot-${slot.start.millisecondsSinceEpoch}',
                        ),
                        label: Text(slot.label),
                        selected: isSelected,
                        onSelected: isSaving
                            ? null
                            : (_) => setState(() {
                                _selectedSlot = slot;
                                _requestId = null;
                                _submitError = null;
                              }),
                      );
                    }).toList(),
                  ),
                ],
                if (_alternativeSlotNotice != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _alternativeSlotNotice!,
                    style: AppointmentVisuals.body,
                  ),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: AppointmentVisuals.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Session note (optional)',
                style: AppointmentVisuals.section,
              ),
              const SizedBox(height: 6),
              const Text(
                'Your personal and contact details from your previous session will be reused automatically.',
                style: AppointmentVisuals.body,
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('follow-up-concern-field'),
                controller: _concernController,
                enabled: !isSaving,
                minLines: 2,
                maxLines: 4,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Focus or note for your follow-up',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        if (_submitError != null) ...[
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: _NoticeBox(
              icon: Icons.error_outline,
              background: const Color(0xFFFBECE9),
              border: const Color(0xFFE7BBB4),
              foreground: const Color(0xFF9B4238),
              message: _submitError!,
            ),
          ),
        ],
        const SizedBox(height: 16),
        const Text(
          'Accepting this follow-up reserves your selected schedule and notifies PACC to finalize confirmation.',
          style: AppointmentVisuals.body,
        ),
      ],
    );
  }

  Widget _buildAcceptedView(
    AppointmentModel current,
    AppointmentModel? linkedFollowUp,
  ) {
    final slotStart = _acceptedSlot?.start ?? linkedFollowUp?.scheduledAt;
    final slotLabel =
        _acceptedSlot?.label ?? linkedFollowUp?.scheduledTime ?? '';
    final location = current.location.trim().isNotEmpty
        ? current.location.trim()
        : 'PACC Office, 2nd Floor, Main Building';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 20),
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            color: const Color(0xFFE0F3E9),
            borderRadius: BorderRadius.circular(28),
          ),
          child: const Icon(Icons.check, size: 40, color: Color(0xFF248166)),
        ),
        const SizedBox(height: 22),
        const Text(
          'Follow-up accepted!',
          style: AppointmentVisuals.title,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),
        const Text(
          'Your follow-up counseling session has been scheduled and linked to your case. Watch for a notification once PACC finalizes confirmation.',
          style: AppointmentVisuals.body,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: AppointmentVisuals.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Accepted follow-up details',
                style: AppointmentVisuals.section,
              ),
              const SizedBox(height: 10),
              if (slotStart != null)
                AppointmentDetailRow(
                  icon: Icons.calendar_today_outlined,
                  label: 'Date',
                  value: _formatWeekdayDate(_toManilaWallClock(slotStart)),
                ),
              if (slotLabel.isNotEmpty)
                AppointmentDetailRow(
                  icon: Icons.schedule,
                  label: 'Time',
                  value: '$slotLabel · Philippine Time (PHT)',
                ),
              AppointmentDetailRow(
                icon: Icons.place_outlined,
                label: 'Location',
                value: location,
              ),
              AppointmentDetailRow(
                icon: Icons.person_outline,
                label: 'Counselor',
                value: _counselorLabel(current),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAlreadyAcceptedView(
    AppointmentModel current,
    AppointmentModel? linkedFollowUp,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          key: const ValueKey('follow-up-already-accepted-card'),
          padding: const EdgeInsets.all(20),
          decoration: AppointmentVisuals.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _OfferStatusChip(
                label: 'Follow-up accepted',
                background: AppointmentVisuals.confirmedSurface,
                foreground: AppointmentVisuals.confirmedInk,
                icon: Icons.check_circle_outline,
              ),
              const SizedBox(height: 14),
              const Text(
                'Your follow-up session is booked',
                style: AppointmentVisuals.title,
              ),
              const SizedBox(height: 8),
              const Text(
                'You have already accepted this counselor follow-up offer.',
                style: AppointmentVisuals.body,
              ),
              if (linkedFollowUp != null) ...[
                const SizedBox(height: 14),
                AppointmentStatusBadge(
                  status: linkedFollowUp.lifecycleStatus,
                  pendingLabel: linkedFollowUp.hasPendingScheduleChange
                      ? linkedFollowUp.pendingScheduleLabel
                      : null,
                ),
                const SizedBox(height: 12),
                AppointmentDetailRow(
                  icon: Icons.calendar_today_outlined,
                  label: 'Date',
                  value: _formatWeekdayDate(
                    _toManilaWallClock(linkedFollowUp.scheduledAt),
                  ),
                ),
                AppointmentDetailRow(
                  icon: Icons.schedule,
                  label: 'Time',
                  value:
                      '${linkedFollowUp.scheduledTime} · Philippine Time (PHT)',
                ),
                AppointmentDetailRow(
                  icon: Icons.place_outlined,
                  label: 'Location',
                  value: linkedFollowUp.location,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildUnavailableOfferView(AppointmentModel current) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppointmentVisuals.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Follow-up offer unavailable',
            style: AppointmentVisuals.title,
          ),
          const SizedBox(height: 10),
          const Text(
            'This follow-up offer is no longer active. You can view your appointments or message PACC if you still need a follow-up session.',
            style: AppointmentVisuals.body,
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar({
    required AppointmentModel current,
    required AppointmentModel? linkedFollowUp,
    required bool isBookedOrAccepted,
    required bool hasOtherActiveAppointment,
    required bool isSaving,
  }) {
    if (_accepted) {
      return SafeArea(
        top: false,
        child: Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (linkedFollowUp != null) ...[
                FilledButton.icon(
                  key: const ValueKey('view-accepted-follow-up-details'),
                  style: AppointmentVisuals.primary,
                  onPressed: () =>
                      showAppointmentDetailsSheet(context, linkedFollowUp),
                  icon: const Icon(Icons.event_note_outlined, size: 18),
                  label: const Text('View Follow-Up Details'),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      );
    }

    if (isBookedOrAccepted) {
      return SafeArea(
        top: false,
        child: Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (linkedFollowUp != null) ...[
                FilledButton.icon(
                  key: const ValueKey('open-booked-follow-up-details'),
                  style: AppointmentVisuals.primary,
                  onPressed: () =>
                      showAppointmentDetailsSheet(context, linkedFollowUp),
                  icon: const Icon(Icons.event_note_outlined, size: 18),
                  label: const Text('View Follow-Up Appointment'),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Back'),
              ),
            ],
          ),
        ),
      );
    }

    if (!current.hasAvailableFollowUpOffer) {
      return SafeArea(
        top: false,
        child: Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Close'),
          ),
        ),
      );
    }

    final canAccept =
        !isSaving &&
        !_checkingSuggestedSlot &&
        !_loadingAlternativeSlots &&
        !hasOtherActiveAppointment &&
        _selectedSlot != null;

    return SafeArea(
      top: false,
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              key: const ValueKey('accept-follow-up-button'),
              style: AppointmentVisuals.primary,
              onPressed: canAccept ? () => _acceptFollowUp(current) : null,
              icon: isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_circle_outline, size: 19),
              label: Text(
                isSaving ? 'Accepting Follow-Up...' : 'Accept Follow-Up',
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _suggestedTimeLabel(AppointmentModel appointment) {
    final raw = (appointment.followUpSuggestedTime ?? '').trim();
    if (raw.isNotEmpty) return raw;
    final suggestedAt = appointment.followUpSuggestedAt;
    if (suggestedAt == null) return '';
    final manila = _toManilaWallClock(suggestedAt);
    final hour = manila.hour % 12 == 0 ? 12 : manila.hour % 12;
    final period = manila.hour < 12 ? 'AM' : 'PM';
    return '${hour.toString().padLeft(2, '0')}:${manila.minute.toString().padLeft(2, '0')} $period';
  }

  String _counselorLabel(AppointmentModel appointment) {
    final name = (appointment.counselorName ?? '').trim();
    return name.isEmpty ? 'PACC Counselor' : name;
  }

  T? _readProviderOrNull<T>(BuildContext context) {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  T? _watchProviderOrNull<T>(BuildContext context) {
    try {
      return context.watch<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }
}

class _OfferStatusChip extends StatelessWidget {
  const _OfferStatusChip({
    required this.label,
    required this.background,
    required this.foreground,
    required this.icon,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: foreground.withValues(alpha: 0.3)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: foreground),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: foreground,
            ),
          ),
        ),
      ],
    ),
  );
}

class _NoticeBox extends StatelessWidget {
  const _NoticeBox({
    required this.icon,
    required this.background,
    required this.border,
    required this.foreground,
    required this.message,
  });

  final IconData icon;
  final Color background;
  final Color border;
  final Color foreground;
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: border),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: foreground),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

String _formatWeekdayDate(DateTime date) {
  const weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  return '${weekdays[date.weekday - 1]}, ${formatAppointmentDate(date)}';
}

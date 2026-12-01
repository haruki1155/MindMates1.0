import 'dart:async';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/appointment_model.dart';
import '../../../models/profile_roles.dart';
import '../../../models/user_model.dart';
import '../../../providers/appointment_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/notification_provider.dart';
import '../../../providers/user_provider.dart';
import '../../../core/widgets/mindmate_bottom_navigation.dart';
import '../../home/screens/home_appointment_calendar_screen.dart';
import '../widgets/appointment_details_sheet.dart';
import '../widgets/appointment_list_view.dart';
import '../../../core/constants/app_colors.dart';
import '../widgets/appointment_presentation.dart';
import '../../notifications/screens/notifications_screen.dart';
import '../domain/best_contact_time.dart';

class PaccCounselingScreen extends StatefulWidget {
  const PaccCounselingScreen({
    super.key,
    this.startBooking = false,
    this.initialConcern,
    this.initialAppointmentId,
    this.showBottomNavigation = true,
    DateTime Function()? nowProvider,
  }) : _nowProvider = nowProvider ?? DateTime.now;

  final DateTime Function() _nowProvider;
  final bool startBooking;
  final String? initialConcern;
  final String? initialAppointmentId;
  final bool showBottomNavigation;

  @override
  State<PaccCounselingScreen> createState() => _PaccCounselingScreenState();
}

class _PaccCounselingScreenState extends State<PaccCounselingScreen> {
  // Distinct keys keep stage-specific validators independent while
  // AnimatedSwitcher temporarily retains an outgoing page.
  static const _draftStorage = FlutterSecureStorage();
  // null = nothing saved yet, true = saved, false = device storage failed.
  bool? _draftSaved;
  // Autosave waits for restore so profile prefill never overwrites a stored draft.
  bool _draftRestored = false;
  Timer? _draftTimer;
  String? _draftUserId;
  Map<String, TextEditingController> get _personalFields => {
    'lastName': _lastNameController, 'firstName': _firstNameController,
    'middleInitial': _middleInitialController, 'age': _ageController,
    'address': _addressController, 'phone': _contactNumberController,
    'email': _emailController, 'facebook': _facebookController,
  };
  Map<String, TextEditingController> get _counselingFields => {
    'concern': _concernController,
  };

  Future<void> _restorePersonal(String uid) async {
    _draftRestored = false;
    _draftUserId = uid;
    final before = _personalFields.map((key, value) => MapEntry(key, value.text));
    final courseBefore = _courseController.text;
    try {
      final raw = await _draftStorage.read(key: 'appointment_personal_v2_$uid');
      if (!mounted || _currentUserId() != uid || raw == null) return;
      final saved = jsonDecode(raw) as Map<String, dynamic>;
      if (_personalFields.entries.any((entry) => entry.value.text != before[entry.key])) return;
      final autoAssignedCourse = _isCourseAutoAssigned(_currentUser());
      if (!autoAssignedCourse && _courseController.text != courseBefore) return;
      setState(() {
        for (final entry in _personalFields.entries) {
          if (saved[entry.key] is String) entry.value.text = saved[entry.key] as String;
        }
        for (final entry in _counselingFields.entries) {
          if (entry.value.text.trim().isEmpty && saved[entry.key] is String) entry.value.text = saved[entry.key] as String;
        }
        _sex = saved['sex'] as String?;
        if (!autoAssignedCourse && saved['course'] is String) {
          _courseController.text = saved['course'] as String;
        }
        _yearLevel = saved['yearLevel'] as String?;
        _preferredContactMethod ??= saved['preferredContactMethod'] as String?;
        _therapyBefore ??= saved['therapyBefore'] as String?;
        final savedBestTime = saved['bestTime'] is String ? parseBestContactTime(saved['bestTime'] as String) : null;
        if (savedBestTime != null && identical(_bestTime, BestContactTime.defaults)) _bestTime = savedBestTime;
        _draftSaved = true;
      });
    } catch (_) { /* A missing/unavailable local store must not block booking. */ }
    finally {
      if (_currentUserId() == uid) _draftRestored = true;
    }
  }

  void _scheduleDraftSave() {
    if (!_draftRestored || _tab != _PaccAppointmentTab.appointNew || _step == _PaccAppointmentStep.confirmation) return;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 600), _saveDraft);
  }

  Future<void> _saveDraft({bool includeCounseling = true}) async {
    _draftTimer?.cancel();
    // Captured owner, not a provider lookup: this also runs from dispose().
    final uid = _draftUserId;
    if (uid == null) return;
    try {
      await _draftStorage.write(key: 'appointment_personal_v2_$uid', value: jsonEncode({
        for (final entry in _personalFields.entries) entry.key: entry.value.text,
        'sex': _sex, 'course': _courseController.text.trim(), 'yearLevel': _yearLevel,
        if (includeCounseling) ...{
          for (final entry in _counselingFields.entries) entry.key: entry.value.text,
          'preferredContactMethod': _preferredContactMethod,
          'therapyBefore': _therapyBefore,
          'bestTime': formatBestContactTime(_bestTime),
        },
      }));
      if (mounted && _currentUserId() == uid) setState(() => _draftSaved = true);
    } catch (_) {
      if (mounted && _currentUserId() == uid) setState(() => _draftSaved = false);
    }
  }

  final _personalFormKey = GlobalKey<FormState>();
  final _counselingFormKey = GlobalKey<FormState>();
  final _lastNameController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _middleInitialController = TextEditingController();
  final _ageController = TextEditingController();
  final _addressController = TextEditingController();
  final _contactNumberController = TextEditingController();
  final _emailController = TextEditingController();
  final _facebookController = TextEditingController();
  final _courseController = TextEditingController();
  final _concernController = TextEditingController();
  BestContactTime _bestTime = BestContactTime.defaults;
  String? _legacyBestTime;

  late _PaccAppointmentTab _tab;
  _PaccAppointmentStep _step = _PaccAppointmentStep.intake;
  late DateTime _visibleMonth;
  DateTime? _selectedDate;
  String? _selectedTime;
  String? _noSlotMessage;
  String? _sex;
  String? _yearLevel;
  String? _preferredContactMethod;
  String? _therapyBefore;
  String? _prefilledUserId;
  String? _loadedUserId;
  bool _initialDetailsHandled = false;
  bool _initialBookingHandled = false;
  List<String> _availableTimes = const [];
  bool _loadingTimes = false;
  int _slotRequestSequence = 0;
  String? _parentAppointmentId;
  String? _bookingRequestId;
  bool _editingFromReview = false;
  DateTime? _scheduleBeforeReviewEdit;
  String? _timeBeforeReviewEdit;
  List<String>? _slotsBeforeReviewEdit;
  String? _slotMessageBeforeReviewEdit;

  DateTime get _today => DateUtils.dateOnly(widget._nowProvider());

  UserModel? _currentUser({bool listen = false}) =>
      (listen
              ? _watchProviderOrNull<UserProvider>()
              : _readProviderOrNull<UserProvider>())
          ?.user;

  bool _isEmployeeUser(UserModel? user) {
    final role = user?.effectivePopulationRole;
    return role == PopulationRole.teaching || role == PopulationRole.nonTeaching;
  }

  String? _profileCollege(UserModel? user) {
    final value = user?.department?.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  String? _profileDepartmentOrSector(UserModel? user) {
    final department = user?.department?.trim() ?? '';
    if (department.isNotEmpty) return department;
    final sector = user?.sector?.trim() ?? '';
    return sector.isEmpty ? null : sector;
  }

  String? _profileCourse(UserModel? user) {
    final value = user?.course?.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  bool _isCourseAutoAssigned(UserModel? user) =>
      !_isEmployeeUser(user) && _profileCourse(user) != null;

  String _effectiveCourseValue(UserModel? user) {
    if (_isCourseAutoAssigned(user)) return _profileCourse(user)!;
    return _courseController.text.trim();
  }

  @override
  void initState() {
    super.initState();
    _tab = _PaccAppointmentTab.myAppointments;
    final today = _today;
    _visibleMonth = DateTime(today.year, today.month);
    for (final controller in [
      ..._personalFields.values,
      _courseController,
      ..._counselingFields.values,
    ]) {
      controller.addListener(_scheduleDraftSave);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final user = _currentUser();
    if (user != null && _prefilledUserId != user.id) {
      _prefilledUserId = user.id;
      _lastNameController.text = user.lastName ?? '';
      _firstNameController.text = user.firstName ?? '';
      _middleInitialController.text = _initial(user.middleName);
      _ageController.clear();
      _addressController.clear();
      _contactNumberController.clear();
      _emailController.text = user.email;
      _facebookController.clear();
      _concernController.text = widget.initialConcern?.trim() ?? '';
      _bestTime = BestContactTime.defaults;
      _legacyBestTime = null;
      _sex = null;
      _courseController.text = _profileCourse(user) ?? '';
      _yearLevel = null;
      _preferredContactMethod = null;
      _therapyBefore = null;
      _selectedDate = null;
      _selectedTime = null;
      _draftSaved = null;
      _restorePersonal(user.id);
    } else if (user != null && _isCourseAutoAssigned(user)) {
      final assignedCourse = _profileCourse(user)!;
      if (_courseController.text != assignedCourse) {
        _courseController.text = assignedCourse;
      }
    }
    final userId = _currentUserId();
    final provider = _readProviderOrNull<AppointmentProvider>();
    if (userId == null || provider == null || _loadedUserId == userId) return;
    _loadedUserId = userId;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (provider.loadedUserId == userId &&
          !provider.isLoading &&
          provider.errorMessage == null) {
        _openInitialBookingAfterVerifiedLoad(provider, userId);
        return;
      }
      await provider.loadAppointments(userId);
      _openInitialBookingAfterVerifiedLoad(provider, userId);
    });
  }

  @override
  void dispose() {
    // Flush a pending autosave so the last edits survive leaving the screen.
    if (_draftTimer?.isActive ?? false) _saveDraft();
    _draftTimer?.cancel();
    _lastNameController.dispose();
    _firstNameController.dispose();
    _middleInitialController.dispose();
    _ageController.dispose();
    _addressController.dispose();
    _contactNumberController.dispose();
    _emailController.dispose();
    _facebookController.dispose();
    _courseController.dispose();
    _concernController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _watchProviderOrNull<AuthProvider>();
    _watchProviderOrNull<UserProvider>();
    _watchProviderOrNull<AppointmentProvider>();
    return Scaffold(
      backgroundColor: _PaccColors.background,
      bottomNavigationBar: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.showBottomNavigation && MediaQuery.viewInsetsOf(context).bottom == 0) const MindMateBottomNavigation(active: MindMateNavDestination.appointments),
        ],
      ),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _PaccHeader(
              title: _tab == _PaccAppointmentTab.myAppointments ? 'My appointments' : switch (_step) {
                _PaccAppointmentStep.intake => 'Your information',
                _PaccAppointmentStep.counseling => 'Counseling details',
                _PaccAppointmentStep.calendar || _PaccAppointmentStep.time => 'Choose date & time',
                _PaccAppointmentStep.review => 'Review request',
                _PaccAppointmentStep.confirmation => 'Request received',
              },
              onBack: _tab == _PaccAppointmentTab.myAppointments ? null : () {
                if (_step == _PaccAppointmentStep.intake || _step == _PaccAppointmentStep.counseling) { _backFromIntake(); }
                else if (_step == _PaccAppointmentStep.calendar || _step == _PaccAppointmentStep.time) { _backFromSchedule(); }
                else if (_step == _PaccAppointmentStep.review) { setState(() => _step = _PaccAppointmentStep.calendar); }
                else { setState(() { _tab = _PaccAppointmentTab.myAppointments; _step = _PaccAppointmentStep.intake; }); }
              },
              backTooltip: _editingFromReview ? 'Back to review' : switch (_step) {
                _PaccAppointmentStep.intake => 'Back to appointments',
                _PaccAppointmentStep.counseling => 'Back to personal information',
                _PaccAppointmentStep.calendar || _PaccAppointmentStep.time => 'Back to counseling details',
                _ => 'Back to date and time',
              },
              unreadCount:
                  _watchProviderOrNull<NotificationProvider>()?.unreadCount ??
                  0,
              onNotificationsTap: _openNotifications,
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  20,
                  20,
                  20,
                  24 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (_tab == _PaccAppointmentTab.appointNew &&
                      _step != _PaccAppointmentStep.confirmation)
                    _BookingStepper(step: _step),
                  const SizedBox(height: 20),
                  AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(begin: const Offset(0, .025), end: Offset.zero).animate(animation),
                        child: child,
                      ),
                    ),
                    child: _buildBody(),
                  ),
          if (_tab == _PaccAppointmentTab.appointNew &&
              (_step != _PaccAppointmentStep.calendar || _selectedDate != null))
            SafeArea(top: false, child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (_step == _PaccAppointmentStep.intake || _step == _PaccAppointmentStep.counseling) Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Semantics(liveRegion: true, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(_draftSaved == false ? Icons.error_outline : _draftSaved == true ? Icons.check_circle_outline : Icons.sync, size: 16, color: _draftSaved == false ? Theme.of(context).colorScheme.error : AppointmentVisuals.teal),
                    const SizedBox(width: 6),
                    Flexible(child: Text(
                      key: const ValueKey('appointment-draft-status'),
                      _draftSaved == false ? 'Unable to save on this device. Your entries stay in this form.' : _draftSaved == true ? 'Saved automatically on this device' : 'Your answers save automatically on this device',
                      style: AppointmentVisuals.body.copyWith(fontSize: 12),
                    )),
                  ])),
                ),
                SizedBox(width: double.infinity, child: FilledButton(
                key: const ValueKey('appointment-stage-action'),
                style: AppointmentVisuals.primary,
                onPressed: (_watchProviderOrNull<AppointmentProvider>()?.isSaving ?? false) || _loadingTimes ||
                    ((_step == _PaccAppointmentStep.calendar || _step == _PaccAppointmentStep.time) && _selectedTime == null)
                    ? null : () {
                      FocusScope.of(context).unfocus();
                      if (_step == _PaccAppointmentStep.intake || _step == _PaccAppointmentStep.counseling) { _validateIntakeForm(); }
                      else if (_step == _PaccAppointmentStep.review) { _confirmAppointment(); }
                      else if (_step == _PaccAppointmentStep.confirmation) { setState(() { _tab = _PaccAppointmentTab.myAppointments; _step = _PaccAppointmentStep.intake; _editingFromReview = false; }); }
                      else { setState(() { _editingFromReview = false; _step = _PaccAppointmentStep.review; }); }
                    },
                child: Text(textAlign: TextAlign.center, switch (_step) {
                  _PaccAppointmentStep.intake => _editingFromReview ? 'Save and return to review' : 'Continue to Counseling Details',
                  _PaccAppointmentStep.counseling => _editingFromReview ? 'Save and return to review' : 'Continue to Date & Time',
                  _PaccAppointmentStep.review => 'Send appointment request',
                  _PaccAppointmentStep.confirmation => 'Back to Appointments',
                  _ => 'Continue to Confirm',
                }),
              )),
              ]),
            )),
                ])))],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    final appointmentProvider = _watchProviderOrNull<AppointmentProvider>();
    _openInitialAppointmentIfReady(
      appointmentProvider?.appointments ?? const [],
    );
    if (_tab == _PaccAppointmentTab.myAppointments) {
      if (appointmentProvider?.isLoading == true) {
        return const _AppointmentLoading(key: ValueKey('appointmentLoading'));
      }
      if (appointmentProvider?.errorMessage != null) {
        return _AppointmentLoadError(
          key: const ValueKey('appointmentLoadError'),
          message: appointmentProvider!.errorMessage!,
          onRetry: _loadAppointments,
        );
      }
      return AppointmentListView(
        key: const ValueKey('myAppointments'),
        appointments: appointmentProvider?.appointments ?? const [],
        onView: _showAppointmentDetails,
        onCalendar: _openMindMateCalendar,
        onBook: _startNewAppointment,
        isSaving: appointmentProvider?.isSaving ?? false,
      );
    }

    return switch (_step) {
      _PaccAppointmentStep.calendar => _CalendarView(
        key: const ValueKey('calendar'),
        visibleMonth: _visibleMonth,
        minimumDate: _today,
        selectedDate: _selectedDate,
        backToReview: _editingFromReview,
        onBack: _backFromSchedule,
        onPreviousMonth: () => setState(() {
          _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month - 1);
        }),
        onNextMonth: () => setState(() {
          _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + 1);
        }),
        onDateSelected: _selectDate,
        timeSelection: _selectedDate == null ? null : _TimeSelectionView(
          selectedDate: _selectedDate,
          selectedTime: _selectedTime,
          availableTimes: _availableTimes,
          noSlotMessage: _noSlotMessage,
          onRetry: () => _selectDate(_selectedDate!),
          isSaving: (appointmentProvider?.isSaving ?? false) || _loadingTimes,
          onBack: () {},
          showBack: false,
          onTimeSelected: (time) => setState(() => _selectedTime = time),
          onNext: () => setState(() {
            _editingFromReview = false;
            _step = _PaccAppointmentStep.review;
          }),
        ),
      ),
      _PaccAppointmentStep.time => _TimeSelectionView(
        key: const ValueKey('time'),
        selectedDate: _selectedDate,
        selectedTime: _selectedTime,
        availableTimes: _availableTimes,
        noSlotMessage: _noSlotMessage,
        onRetry: () => _selectDate(_selectedDate!),
        isSaving: (appointmentProvider?.isSaving ?? false) || _loadingTimes,
        onBack: () => setState(() => _step = _PaccAppointmentStep.calendar),
        onTimeSelected: (time) => setState(() => _selectedTime = time),
        onNext: () => setState(() {
            _editingFromReview = false;
            _step = _PaccAppointmentStep.review;
          }),
      ),
      _PaccAppointmentStep.intake || _PaccAppointmentStep.counseling =>
          _buildIntakeFormView(),
      _PaccAppointmentStep.review => _buildReviewView(appointmentProvider),
      _PaccAppointmentStep.confirmation => _ConfirmationView(
        key: const ValueKey('confirmation'),
        selectedDate: _selectedDate,
        selectedTime: _selectedTime,
        onReturn: () => setState(() {
          _tab = _PaccAppointmentTab.myAppointments;
          _step = _PaccAppointmentStep.intake;
          _editingFromReview = false;
        }),
      ),
    };
  }

  Widget _buildIntakeFormView() {
    final user = _currentUser(listen: true);
    final isEmployee = _isEmployeeUser(user);
    final courseAutoAssigned = _isCourseAutoAssigned(user);
    final assignedCollege = isEmployee ? null : _profileCollege(user);
    final courseLabel = switch (user?.effectivePopulationRole) {
      PopulationRole.teaching => 'Course / Department*',
      PopulationRole.nonTeaching => 'Course / Office*',
      _ => 'Course*',
    };
    final courseHint = switch (user?.effectivePopulationRole) {
      PopulationRole.teaching => 'Enter your course or department',
      PopulationRole.nonTeaching => 'Enter your office or department',
      _ => 'Enter your course',
    };
    return _IntakeFormView(
      key: ValueKey(
        _step == _PaccAppointmentStep.intake ? 'intake' : 'counselingDetails',
      ),
      formKey: _step == _PaccAppointmentStep.intake
          ? _personalFormKey
          : _counselingFormKey,
      isPersonal: _step == _PaccAppointmentStep.intake,
      editingFromReview: _editingFromReview,
      lastNameController: _lastNameController,
      firstNameController: _firstNameController,
      middleInitialController: _middleInitialController,
      ageController: _ageController,
      addressController: _addressController,
      contactNumberController: _contactNumberController,
      emailController: _emailController,
      facebookController: _facebookController,
      courseController: _courseController,
      assignedCollege: assignedCollege,
      courseAutoAssigned: courseAutoAssigned,
      courseLabel: courseLabel,
      courseHint: courseHint,
      concernController: _concernController,
      bestTime: _bestTime,
      onBestTimeChanged: (value) {
        setState(() {
          _bestTime = value;
          _legacyBestTime = null;
        });
        _scheduleDraftSave();
      },
      sex: _sex,
      yearLevel: _yearLevel,
      showYearLevel: !isEmployee,
      preferredContactMethod: _preferredContactMethod,
      therapyBefore: _therapyBefore,
      onSexChanged: (value) {
        setState(() => _sex = value);
        _scheduleDraftSave();
      },
      onYearLevelChanged: (value) {
        setState(() => _yearLevel = value);
        _scheduleDraftSave();
      },
      onPreferredContactMethodChanged: (value) {
        setState(() => _preferredContactMethod = value);
        _scheduleDraftSave();
      },
      onTherapyBeforeChanged: (value) {
        setState(() => _therapyBefore = value);
        _scheduleDraftSave();
      },
      onBack: _backFromIntake,
      onNext: _validateIntakeForm,
    );
  }

  Widget _buildReviewView(AppointmentProvider? appointmentProvider) {
    final user = _currentUser(listen: true);
    final isEmployee = _isEmployeeUser(user);
    final assignedCollege = isEmployee ? null : _profileCollege(user);
    final courseReviewLabel = switch (user?.effectivePopulationRole) {
      PopulationRole.teaching => 'Course / Department',
      PopulationRole.nonTeaching => 'Course / Office',
      _ => 'Course',
    };
    return _BookingReviewView(
      key: const ValueKey('review'),
      selectedDate: _selectedDate,
      selectedTime: _selectedTime,
      fullName: '${_firstNameController.text.trim()} '
          '${_middleInitialController.text.trim()} '
          '${_lastNameController.text.trim()}'.trim(),
      age: _ageController.text.trim(),
      sex: _sex,
      address: _addressController.text.trim(),
      contactNumber: _contactNumberController.text.trim(),
      email: _emailController.text.trim(),
      facebook: _facebookController.text.trim(),
      college: assignedCollege,
      course: _effectiveCourseValue(user),
      courseLabel: courseReviewLabel,
      yearLevel: isEmployee ? null : _yearLevel,
      showYearLevel: !isEmployee,
      preferredContactMethod: _preferredContactMethod,
      therapyBefore: _therapyBefore,
      concern: _concernController.text.trim(),
      bestTime: _legacyBestTime ?? formatBestContactTime(_bestTime),
      isSaving: appointmentProvider?.isSaving ?? false,
      onBack: () => setState(() => _step = _PaccAppointmentStep.calendar),
      onEditPersonal: () => _editReviewSection(_PaccAppointmentStep.intake),
      onEditCounseling: () =>
          _editReviewSection(_PaccAppointmentStep.counseling),
      onEditSchedule: () => _editReviewSection(_PaccAppointmentStep.calendar),
      onConfirm: _confirmAppointment,
    );
  }

  Future<void> _selectDate(DateTime date) async {
    final requestSequence = ++_slotRequestSequence;
    setState(() {
      _selectedDate = date;
      _selectedTime = null;
      _availableTimes = const [];
      _noSlotMessage = null;
      _loadingTimes = true;
    });
    final provider = _readProviderOrNull<AppointmentProvider>();
    final slots = await provider?.getAvailableSlots(date) ?? const [];
    if (!mounted || requestSequence != _slotRequestSequence || _selectedDate != date) return;
    setState(() {
      _availableTimes = slots.map((slot) => slot.label).toList(growable: false);
      _noSlotMessage = slots.isEmpty
          ? provider?.slotAvailabilityMessage ??
                'No appointment times are available for this date. Please choose another date.'
          : null;
      _loadingTimes = false;
    });
  }

  @override
  void didUpdateWidget(covariant PaccCounselingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialAppointmentId != widget.initialAppointmentId) {
      _initialDetailsHandled = false;
    }
  }

  void _openInitialAppointmentIfReady(List<AppointmentModel> appointments) {
    final id = widget.initialAppointmentId;
    if (_initialDetailsHandled || id == null || id.isEmpty) return;
    final appointment = appointments.where((item) => item.id == id).firstOrNull;
    if (appointment == null) return;
    _initialDetailsHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showAppointmentDetails(appointment);
    });
  }

  void _startNewAppointment([AppointmentModel? priorAppointment]) {
    final appointments =
        _readProviderOrNull<AppointmentProvider>()?.appointments ??
        const <AppointmentModel>[];
    if (appointments.any((appointment) => appointment.isActive)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'You already have an active appointment. Please complete your current appointment before booking another one.',
          ),
        ),
      );
      return;
    }
    final today = _today;
    setState(() {
      _tab = _PaccAppointmentTab.appointNew;
      _step = _PaccAppointmentStep.intake;
      _editingFromReview = false;
      _scheduleBeforeReviewEdit = null;
      _timeBeforeReviewEdit = null;
      _slotsBeforeReviewEdit = null;
      _slotMessageBeforeReviewEdit = null;
      _selectedDate = null;
      _selectedTime = null;
      _visibleMonth = DateTime(today.year, today.month);
      _parentAppointmentId = priorAppointment?.hasAvailableFollowUpOffer == true
          ? priorAppointment?.id
          : null;
      _bookingRequestId = _newBookingRequestId();
      _legacyBestTime = null;
      final user = _currentUser();
      if (_isCourseAutoAssigned(user)) {
        _courseController.text = _profileCourse(user)!;
      } else if (priorAppointment != null) {
        _courseController.text = priorAppointment.course ?? '';
      }
      if (priorAppointment != null) {
        _ageController.text = priorAppointment.age?.toString() ?? '';
        _addressController.text = priorAppointment.address ?? '';
        _contactNumberController.text = priorAppointment.contactNumber;
        _emailController.text = priorAppointment.email;
        _facebookController.text = priorAppointment.facebook ?? '';
        _concernController.text = priorAppointment.concern;
        final previousBestTime = priorAppointment.bestTime ?? '';
        final parsedBestTime = parseBestContactTime(previousBestTime);
        _bestTime = parsedBestTime ?? BestContactTime.defaults;
        if (previousBestTime.isNotEmpty && parsedBestTime == null) {
          _legacyBestTime = previousBestTime;
        }
        _sex = priorAppointment.sex;
        _yearLevel = priorAppointment.yearLevel;
        _preferredContactMethod = priorAppointment.preferredContactMethod;
        _therapyBefore = priorAppointment.therapyBefore;
      }
    });
  }

  void _backFromIntake() {
    setState(() {
      if (_editingFromReview) {
        _editingFromReview = false;
        _step = _PaccAppointmentStep.review;
      } else if (_step == _PaccAppointmentStep.counseling) {
        _step = _PaccAppointmentStep.intake;
      } else {
        _tab = _PaccAppointmentTab.myAppointments;
      }
    });
  }

  void _backFromSchedule() {
    setState(() {
      if (_editingFromReview) {
        // Leaving schedule editing without continuing restores the review's
        // original slot, including when the user inspected another date.
        ++_slotRequestSequence;
        _selectedDate = _scheduleBeforeReviewEdit;
        _selectedTime = _timeBeforeReviewEdit;
        _availableTimes = _slotsBeforeReviewEdit ?? const [];
        _noSlotMessage = _slotMessageBeforeReviewEdit;
        _loadingTimes = false;
        _editingFromReview = false;
        _step = _PaccAppointmentStep.review;
      } else {
        _step = _PaccAppointmentStep.counseling;
      }
    });
  }

  void _editReviewSection(_PaccAppointmentStep destination) {
    final saving = _readProviderOrNull<AppointmentProvider>()?.isSaving ?? false;
    if (saving) return;
    setState(() {
      if (destination == _PaccAppointmentStep.calendar) {
        _scheduleBeforeReviewEdit = _selectedDate;
        _timeBeforeReviewEdit = _selectedTime;
        _slotsBeforeReviewEdit = List<String>.of(_availableTimes);
        _slotMessageBeforeReviewEdit = _noSlotMessage;
      }
      _editingFromReview = true;
      _step = destination;
    });
  }

  // Mirrors the existing visible validators. Review may be reached after a
  // user presses Back from an edit, so submission must reject invalid drafts.
  bool get _personalDataValid =>
      _lastNameController.text.trim().isNotEmpty &&
      _firstNameController.text.trim().isNotEmpty &&
      _ageController.text.trim().isNotEmpty &&
      _addressController.text.trim().isNotEmpty &&
      _contactNumberController.text.trim().isNotEmpty &&
      _emailController.text.trim().isNotEmpty &&
      _emailController.text.contains('@') &&
      _facebookController.text.trim().isNotEmpty &&
      _sex != null &&
      _effectiveCourseValue(_currentUser()).isNotEmpty &&
      (_isEmployeeUser(_currentUser()) || _yearLevel != null);

  bool get _counselingDataValid =>
      _preferredContactMethod != null &&
      _therapyBefore != null &&
      _concernController.text.trim().isNotEmpty &&
      _bestTime.isValidRange;

  void _validateIntakeForm() {
    final personal = _step == _PaccAppointmentStep.intake;
    final formState = personal
        ? _personalFormKey.currentState
        : _counselingFormKey.currentState;
    final fieldValid = formState?.validate() ?? false;
    final currentUser = _currentUser();
    final selectionValid = personal
        ? _sex != null &&
            _effectiveCourseValue(currentUser).isNotEmpty &&
            (_isEmployeeUser(currentUser) || _yearLevel != null)
        : _preferredContactMethod != null && _therapyBefore != null;
    if (!fieldValid || !selectionValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please complete all required fields.')),
      );
      setState(() {});
      return;
    }

    setState(() {
      if (_editingFromReview) {
        _step = _PaccAppointmentStep.review;
        _editingFromReview = false;
      } else {
        _step = personal
            ? _PaccAppointmentStep.counseling
            : _PaccAppointmentStep.calendar;
      }
    });
  }

  Future<void> _confirmAppointment() async {
    final saving = _readProviderOrNull<AppointmentProvider>()?.isSaving ?? false;
    if (saving) return;
    if (!_personalDataValid || !_counselingDataValid) {
      setState(() {
        _editingFromReview = false;
        _step = !_personalDataValid
            ? _PaccAppointmentStep.intake
            : _PaccAppointmentStep.counseling;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please complete all required fields.')),
      );
      return;
    }
    if (_selectedDate == null || _selectedTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please choose a date and time first.')),
      );
      return;
    }

    final userId = _currentUserId();
    if (userId == null || userId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in to book an appointment.')),
      );
      return;
    }

    final provider = _readProviderOrNull<AppointmentProvider>();
    if (provider == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to save appointment.')),
      );
      return;
    }
    if (provider.isSaving) return;

    final user = _currentUser();
    final appointment = AppointmentModel(
      id: '',
      userId: userId,
      fullName:
          '${_lastNameController.text.trim()}, ${_firstNameController.text.trim()} ${_middleInitialController.text.trim()}'
              .trim(),
      age: int.tryParse(_ageController.text.trim()),
      address: _addressController.text.trim(),
      contactNumber: _contactNumberController.text.trim(),
      email: _emailController.text.trim(),
      facebook: _facebookController.text.trim(),
      sex: _sex,
      course: _effectiveCourseValue(user),
      department: _profileDepartmentOrSector(user),
      yearLevel: _isEmployeeUser(user) ? null : _yearLevel,
      preferredContactMethod: _preferredContactMethod!,
      therapyBefore: _therapyBefore,
      concern: _concernController.text.trim(),
      bestTime: _legacyBestTime ?? formatBestContactTime(_bestTime),
      scheduledAt: _scheduledAt(_selectedDate!, _selectedTime!),
      scheduledTime: _selectedTime!,
      location: 'PACC Office, 2nd Floor, Main Building',
      status: AppointmentStatus.requested.value,
      createdAt: DateTime.now(),
      parentAppointmentId: _parentAppointmentId,
    );

    final saved = await provider.createAppointment(
      appointment,
      requestId: _bookingRequestId ??= _newBookingRequestId(),
    );
    if (!mounted) return;
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(provider.errorMessage ?? 'Unable to save appointment.'),
        ),
      );
      return;
    }
    setState(() => _step = _PaccAppointmentStep.confirmation);
    // The request is sent; keep reusable personal info but drop the counseling draft.
    unawaited(_saveDraft(includeCounseling: false));
  }

  String _newBookingRequestId() =>
      'booking_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

  void _showAppointmentDetails(AppointmentModel appointment) {
    showAppointmentDetailsSheet(
      context,
      appointment,
      onBookAppointment: () {
        final latest = _readProviderOrNull<AppointmentProvider>()?.appointments.where(
          (item) => item.id == appointment.id && item.userId == _currentUserId(),
        );
        if (latest == null || latest.isEmpty) return;
        _startNewAppointment(latest.first);
      },
    );
  }

  void _openMindMateCalendar(AppointmentModel appointment) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            HomeAppointmentCalendarScreen(initialDate: appointment.scheduledAt),
      ),
    );
  }

  Future<void> _loadAppointments() async {
    final userId = _currentUserId();
    final provider = _readProviderOrNull<AppointmentProvider>();
    if (userId != null && provider != null) {
      await provider.loadAppointments(userId);
      _openInitialBookingAfterVerifiedLoad(provider, userId);
    }
  }

  void _openInitialBookingAfterVerifiedLoad(
    AppointmentProvider provider,
    String userId,
  ) {
    if (!mounted ||
        !widget.startBooking ||
        _initialBookingHandled ||
        provider.isLoading ||
        provider.errorMessage != null ||
        provider.loadedUserId != userId) {
      return;
    }
    _initialBookingHandled = true;
    _startNewAppointment();
  }

  void _openNotifications() {
    final userId = _currentUserId();
    if (userId == null || userId.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationsScreen(userId: userId),
      ),
    );
  }

  String? _currentUserId() {
    final auth = _readProviderOrNull<AuthProvider>();
    final authId = auth?.userId ?? auth?.hydrateCurrentUser();
    if (authId != null && authId.isNotEmpty) return authId;
    return _readProviderOrNull<UserProvider>()?.user?.id;
  }

  static DateTime _scheduledAt(DateTime date, String time) {
    final parts = time.split(' ');
    final clock = parts.first.split(':');
    var hour = int.tryParse(clock.first) ?? 0;
    final minute = int.tryParse(clock.length > 1 ? clock[1] : '') ?? 0;
    final meridiem = parts.length > 1 ? parts[1].toUpperCase() : '';
    if (meridiem == 'PM' && hour != 12) hour += 12;
    if (meridiem == 'AM' && hour == 12) hour = 0;
    return DateTime(date.year, date.month, date.day, hour, minute);
  }

  T? _readProviderOrNull<T>() {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  T? _watchProviderOrNull<T>() {
    try {
      return context.watch<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  String _initial(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return '';
    return '${text[0].toUpperCase()}.';
  }
}

class _PaccHeader extends StatelessWidget {
  const _PaccHeader({required this.title, required this.unreadCount, required this.onNotificationsTap, this.onBack, required this.backTooltip});
  final String title, backTooltip;
  final int unreadCount;
  final VoidCallback onNotificationsTap;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => AppointmentPageHeader(
    title: title,
    subtitle: onBack == null ? 'A space to plan your next conversation.' : title == 'Request received' ? 'Your request has been sent to PACC' : 'Request an appointment',
    onBack: onBack, backTooltip: backTooltip,
    trailing: onBack != null ? null : Semantics(
      button: true, label: unreadCount == 0 ? 'Notifications' : '$unreadCount unread notifications',
      child: IconButton(tooltip: 'Notifications', onPressed: onNotificationsTap, icon: Badge.count(isLabelVisible: unreadCount > 0, count: unreadCount, child: const Icon(Icons.notifications_none_rounded))),
    ),
  );
}

class _AppointmentLoading extends StatelessWidget {
  const _AppointmentLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 80),
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _AppointmentLoadError extends StatelessWidget {
  const _AppointmentLoadError({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Text(message, textAlign: TextAlign.center, style: _PaccText.body),
          const SizedBox(height: 16),
          _YellowButton(label: 'Try again', onTap: onRetry),
        ],
      ),
    );
  }
}

// Legacy private composition retained while shared cards are used by
// [AppointmentListView]. It offers no schedule acceptance action.
// ignore: unused_element
class _MyAppointmentsView extends StatelessWidget {
  // ignore: unused_element_parameter
  const _MyAppointmentsView({
    required this.appointments,
    required this.onAppoint,
    required this.onViewDetails,
    required this.onAddToCalendar,
    required this.onCancel,
    required this.onRequestReschedule,
    required this.onBookAgain,
  });

  final List<AppointmentModel> appointments;
  final VoidCallback onAppoint;
  final ValueChanged<AppointmentModel> onViewDetails;
  final ValueChanged<AppointmentModel> onAddToCalendar;
  final ValueChanged<AppointmentModel> onCancel;
  final ValueChanged<AppointmentModel> onRequestReschedule;
  final VoidCallback onBookAgain;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _EmergencyHelpCard(),
        const SizedBox(height: 18),
        Row(
          children: [
            const Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: 6),
                child: Text('Upcoming Appointments', style: _PaccText.title),
              ),
            ),
            TextButton.icon(
              onPressed: onAppoint,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('New appointment'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (appointments.isEmpty)
          _EmptyAppointmentCard(onAppoint: onAppoint)
        else
          for (final appointment in appointments) ...[
            _AppointmentCard(
              appointment: appointment,
              onViewDetails: () => onViewDetails(appointment),
              onAddToCalendar: () => onAddToCalendar(appointment),
              onCancel: () => onCancel(appointment),
              onRequestReschedule: () => onRequestReschedule(appointment),
              onBookAgain: onBookAgain,
            ),
            const SizedBox(height: 14),
          ],
      ],
    );
  }
}

class _EmergencyHelpCard extends StatelessWidget {
  const _EmergencyHelpCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      decoration: _PaccDecor.card(
        color: const Color(0xFFFFE58B),
        radius: 14,
        borderColor: const Color(0x33CC9800),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: _PaccColors.sunButton,
                child: Icon(Icons.phone_in_talk_outlined, color: Colors.black),
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Need immediate help?',
                  style: _PaccText.cardTitleLarge,
                ),
              ),
            ],
          ),
          SizedBox(height: 8),
          Padding(
            padding: EdgeInsets.only(left: 48),
            child: Text(
              'PACC Crisis Hotline available 24/7',
              style: _PaccText.body,
            ),
          ),
          SizedBox(height: 14),
          Padding(
            padding: EdgeInsets.only(left: 48),
            child: _ContactRow(
              icon: Icons.call_outlined,
              text: '+63 912 345 6789',
            ),
          ),
          SizedBox(height: 8),
          Padding(
            padding: EdgeInsets.only(left: 48),
            child: _ContactRow(
              icon: Icons.mail_outline,
              text: 'pacc@ucu.edu.ph',
              underline: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.icon,
    required this.text,
    this.underline = false,
  });

  final IconData icon;
  final String text;
  final bool underline;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Colors.black),
        const SizedBox(width: 10),
        Text(
          text,
          style: TextStyle(
            color: Colors.black,
            fontSize: 12,
            fontWeight: FontWeight.w900,
            decoration: underline ? TextDecoration.underline : null,
          ),
        ),
      ],
    );
  }
}

class _EmptyAppointmentCard extends StatelessWidget {
  const _EmptyAppointmentCard({required this.onAppoint});

  final VoidCallback onAppoint;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 26, 18, 24),
      decoration: _PaccDecor.card(borderColor: _PaccColors.sunButton),
      child: Column(
        children: [
          const Icon(Icons.calendar_month, size: 56, color: Color(0xFFA66A6A)),
          const SizedBox(height: 8),
          const Text('No upcoming appointments', style: _PaccText.body),
          const SizedBox(height: 16),
          SizedBox(
            width: 164,
            child: _YellowButton(label: 'Appoint a Session', onTap: onAppoint),
          ),
        ],
      ),
    );
  }
}

class _AppointmentCard extends StatelessWidget {
  const _AppointmentCard({
    required this.appointment,
    required this.onViewDetails,
    required this.onAddToCalendar,
    required this.onCancel,
    required this.onRequestReschedule,
    required this.onBookAgain,
  });

  final AppointmentModel appointment;
  final VoidCallback onViewDetails;
  final VoidCallback onAddToCalendar;
  final VoidCallback onCancel;
  final VoidCallback onRequestReschedule;
  final VoidCallback onBookAgain;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      decoration: _PaccDecor.card(borderColor: _PaccColors.sunButton),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  appointment.fullName,
                  style: _PaccText.cardTitleLarge,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFDF7E),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  appointment.lifecycleStatus.label,
                  style: _PaccText.tinyBold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          _DetailLine(
            icon: Icons.calendar_today_outlined,
            text: _formatFullDate(appointment.scheduledAt),
          ),
          _DetailLine(icon: Icons.schedule, text: appointment.scheduledTime),
          _DetailLine(icon: Icons.place_outlined, text: appointment.location),
          const Divider(height: 28),
          const Text('Concern', style: _PaccText.cardTitle),
          const SizedBox(height: 10),
          Text(appointment.concern, style: _PaccText.body),
          const SizedBox(height: 18),
          _AppointmentActions(
            appointment: appointment,
            onViewDetails: onViewDetails,
            onAddToCalendar: onAddToCalendar,
            onCancel: onCancel,
            onRequestReschedule: onRequestReschedule,
            onBookAgain: onBookAgain,
          ),
        ],
      ),
    );
  }
}

class _AppointmentActions extends StatelessWidget {
  const _AppointmentActions({
    required this.appointment,
    required this.onViewDetails,
    required this.onAddToCalendar,
    required this.onCancel,
    required this.onRequestReschedule,
    required this.onBookAgain,
  });
  final AppointmentModel appointment;
  final VoidCallback onViewDetails;
  final VoidCallback onAddToCalendar;
  final VoidCallback onCancel;
  final VoidCallback onRequestReschedule;
  final VoidCallback onBookAgain;

  @override
  Widget build(BuildContext context) {
    final status = appointment.lifecycleStatus;
    final actions = <Widget>[
      _SmallYellowButton(label: 'View Details', onTap: onViewDetails),
    ];
    if (status == AppointmentStatus.confirmed) {
      actions.addAll([
        _SmallYellowButton(label: 'Add to Calendar', onTap: onAddToCalendar),
      ]);
    } else if (status == AppointmentStatus.requested ||
        status == AppointmentStatus.legacyRequested) {
    } else if (status == AppointmentStatus.rescheduleProposed) {
      actions.addAll([
        _SmallYellowButton(label: 'View Details', onTap: onViewDetails),
      ]);
    } else if (status == AppointmentStatus.cancelled) {
      actions.add(_SmallYellowButton(label: 'Book Again', onTap: onBookAgain));
    } else if (status == AppointmentStatus.completed &&
        appointment.followUpRecommended) {
      actions.add(
        _SmallYellowButton(label: 'Book Follow-up', onTap: onBookAgain),
      );
    } else if (status == AppointmentStatus.noShow) {
      actions.add(
        _SmallYellowButton(
          label: 'Book Another Appointment',
          onTap: onBookAgain,
        ),
      );
    } else if (status == AppointmentStatus.declined) {
      actions.add(
        _SmallYellowButton(
          label: 'Request New Appointment',
          onTap: onBookAgain,
        ),
      );
    }
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: actions
          .map((action) => SizedBox(width: 150, child: action))
          .toList(),
    );
  }
}

class _CalendarView extends StatelessWidget {
  const _CalendarView({
    super.key,
    required this.visibleMonth,
    required this.minimumDate,
    required this.selectedDate,
    required this.onBack,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onDateSelected,
    this.backToReview = false,
    this.timeSelection,
  });

  final DateTime visibleMonth;
  final DateTime minimumDate;
  final DateTime? selectedDate;
  final VoidCallback onBack;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final ValueChanged<DateTime> onDateSelected;
  final Widget? timeSelection;
  final bool backToReview;

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateUtils.getDaysInMonth(
      visibleMonth.year,
      visibleMonth.month,
    );
    final firstWeekday = DateTime(
      visibleMonth.year,
      visibleMonth.month,
    ).weekday;
    final leadingSlots = firstWeekday % 7;
    final totalSlots = leadingSlots + daysInMonth;
    final monthLabel = _formatMonth(visibleMonth);

    return Container(
      key: key,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
      decoration: _PaccDecor.card(radius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Appointment Schedule', style: _PaccText.title),
          const SizedBox(height: 12),
          Row(
            children: [
              _RoundIconButton(
                icon: Icons.chevron_left,
                onTap: onPreviousMonth,
                tooltip: 'Previous month',
              ),
              Expanded(
                child: Center(
                  child: Text(monthLabel, style: _PaccText.monthTitle),
                ),
              ),
              _RoundIconButton(
                icon: Icons.chevron_right,
                onTap: onNextMonth,
                tooltip: 'Next month',
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Row(
            children: [
              // Grid is Sunday-first (leadingSlots = weekday % 7).
              _WeekdayLabel('Sun'),
              _WeekdayLabel('Mon'),
              _WeekdayLabel('Tue'),
              _WeekdayLabel('Wed'),
              _WeekdayLabel('Thu'),
              _WeekdayLabel('Fri'),
              _WeekdayLabel('Sat'),
            ],
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: ((totalSlots + 6) ~/ 7) * 7,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 10,
              crossAxisSpacing: 8,
              childAspectRatio: 1.05,
            ),
            itemBuilder: (context, index) {
              final day = index - leadingSlots + 1;
              if (day < 1 || day > daysInMonth) return const SizedBox.shrink();
              final date = DateTime(visibleMonth.year, visibleMonth.month, day);
              final enabled = !date.isBefore(DateUtils.dateOnly(minimumDate));
              final selected =
                  selectedDate != null &&
                  DateUtils.isSameDay(selectedDate, date);
              return _CalendarDayButton(
                day: day,
                selected: selected,
                suggested: false,
                enabled: enabled,
                onTap: () => onDateSelected(date),
              );
            },
          ),
          if (timeSelection != null) ...[
            const SizedBox(height: 24),
            timeSelection!,
          ],
        ],
      ),
    );
  }
}

class _TimeSelectionView extends StatelessWidget {
  const _TimeSelectionView({
    super.key,
    required this.selectedDate,
    required this.selectedTime,
    required this.availableTimes,
    required this.noSlotMessage,
    required this.onRetry,
    required this.isSaving,
    required this.onBack,
    required this.onTimeSelected,
    required this.onNext,
    this.showBack = true,
  });

  final DateTime? selectedDate;
  final String? selectedTime;
  final List<String> availableTimes;
  final String? noSlotMessage;
  final VoidCallback onRetry;
  final bool isSaving;
  final VoidCallback onBack;
  final ValueChanged<String> onTimeSelected;
  final VoidCallback onNext;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (showBack)
              IconButton(
                tooltip: 'Back to calendar',
                onPressed: onBack,
                icon: const Icon(Icons.chevron_left),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Choose Time', style: _PaccText.title),
                  Text(
                    selectedDate == null
                        ? 'Choose a date'
                        : _formatWeekdayMonthDay(selectedDate!),
                    style: _PaccText.subtitle,
                  ),
                ],
              ),
            ),
          ],
        ),
        const Text(
          'Philippine Time (PHT)',
          style: _PaccText.body,
        ),
        const SizedBox(height: 22),
        if (isSaving)
          const LinearProgressIndicator(
            semanticsLabel: 'Loading appointment times',
          )
        else if (availableTimes.isEmpty) ...[
          Text(
            noSlotMessage ??
                'No appointment times are available for this date. Please choose another date.',
            style: _PaccText.body,
          ),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry appointment times'),
          ),
        ] else ...[
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const ValueKey('appointment-time-picker'),
              icon: const Icon(Icons.schedule),
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 52)),
              label: Text(selectedTime ?? 'Choose appointment time'),
              onPressed: () async {
                final picked = await showTimePicker(
                  context: context,
                  helpText: 'Appointment time (PHT)',
                  initialTime: tryParseAppointmentClock(selectedTime ?? availableTimes.first) ?? const TimeOfDay(hour: 9, minute: 0),
                );
                if (picked == null || !context.mounted) return;
                final matchingTimes = availableTimes.where((label) => tryParseAppointmentClock(label) == picked);
                if (matchingTimes.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('That time is unavailable. Choose a whole-hour start within the available times.'),
                  ));
                  return;
                }
                onTimeSelected(matchingTimes.first);
              },
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFFF1F6F2), borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              const Text('Available appointment times', textAlign: TextAlign.center, style: AppointmentVisuals.section),
              const SizedBox(height: 10),
              for (final range in appointmentTimeRanges(availableTimes)) Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text(range, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppointmentVisuals.teal)),
              ),
              const SizedBox(height: 8),
              const Text('PHT - whole-hour starts only', textAlign: TextAlign.center, style: AppointmentVisuals.body),
            ]),
          ),
        ],
        const SizedBox(height: 34),
        const _ReminderCard(),
        const SizedBox(height: 34),
      ],
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4CC),
        border: Border.all(color: const Color(0xFFE6BE42)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Text(
        'PACC handles your information with care. Ask your counselor about privacy and its limits.',
        style: _PaccText.body,
      ),
    );
  }
}

class _IntakeFormView extends StatelessWidget {
  const _IntakeFormView({
    super.key,
    required this.formKey,
    required this.isPersonal,
    required this.editingFromReview,
    required this.lastNameController,
    required this.firstNameController,
    required this.middleInitialController,
    required this.ageController,
    required this.addressController,
    required this.contactNumberController,
    required this.emailController,
    required this.facebookController,
    required this.courseController,
    required this.assignedCollege,
    required this.courseAutoAssigned,
    required this.courseLabel,
    required this.courseHint,
    required this.concernController,
    required this.bestTime,
    required this.onBestTimeChanged,
    required this.sex,
    required this.yearLevel,
    required this.showYearLevel,
    required this.preferredContactMethod,
    required this.therapyBefore,
    required this.onSexChanged,
    required this.onYearLevelChanged,
    required this.onPreferredContactMethodChanged,
    required this.onTherapyBeforeChanged,
    required this.onBack,
    required this.onNext,
  });

  final GlobalKey<FormState> formKey;
  final bool isPersonal;
  final bool editingFromReview;
  final TextEditingController lastNameController;
  final TextEditingController firstNameController;
  final TextEditingController middleInitialController;
  final TextEditingController ageController;
  final TextEditingController addressController;
  final TextEditingController contactNumberController;
  final TextEditingController emailController;
  final TextEditingController facebookController;
  final TextEditingController courseController;
  final String? assignedCollege;
  final bool courseAutoAssigned;
  final String courseLabel;
  final String courseHint;
  final TextEditingController concernController;
  final BestContactTime bestTime;
  final ValueChanged<BestContactTime> onBestTimeChanged;
  final String? sex;
  final String? yearLevel;
  final bool showYearLevel;
  final String? preferredContactMethod;
  final String? therapyBefore;
  final ValueChanged<String?> onSexChanged;
  final ValueChanged<String?> onYearLevelChanged;
  final ValueChanged<String?> onPreferredContactMethodChanged;
  final ValueChanged<String?> onTherapyBeforeChanged;
  final VoidCallback onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        children: [
          Align(alignment: Alignment.centerLeft, child: Text(isPersonal ? "Let's start with you" : 'How can we support you?', style: AppointmentVisuals.title.copyWith(fontSize: 21))),
          const SizedBox(height: 10),
          Text(isPersonal ? 'Some information is filled in from your profile. Please check it carefully and complete the remaining required fields.' : 'Share what you feel comfortable writing. This helps PACC understand your request before your session.', style: AppointmentVisuals.body),
          const SizedBox(height: 22),
          if (isPersonal) _FormSection(
            number: 1,
            title: 'Personal Information',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _FieldLabel('Full Name*'),
                Row(
                  children: [
                    Expanded(
                      child: _PaccTextField(
                        fieldKey: const ValueKey('intake-first-name'),
                        controller: firstNameController,
                        hint: 'First Name',
                        validator: _required,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _PaccTextField(
                        fieldKey: const ValueKey('intake-last-name'),
                        controller: lastNameController,
                        hint: 'Last Name',
                        validator: _required,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _PaccTextField(
                  fieldKey: const ValueKey('intake-middle-initial'),
                  controller: middleInitialController,
                  hint: 'M.I. (optional)',
                ),
                const SizedBox(height: 14),
                const _FieldLabel('Age*'),
                _PaccTextField(
                  fieldKey: const ValueKey('intake-age'),
                  controller: ageController,
                  hint: 'e.g. 20',
                  keyboardType: TextInputType.number,
                  validator: _required,
                ),
                const SizedBox(height: 14),
                _RadioGroup(
                  label: 'Sex*',
                  value: sex,
                  options: const [
                    'Female',
                    'Male',
                    'Prefer not to say',
                    'Other',
                  ],
                  onChanged: onSexChanged,
                ),
                const SizedBox(height: 14),
                const _FieldLabel('Complete Address*'),
                _PaccTextField(
                  fieldKey: const ValueKey('intake-address'),
                  controller: addressController,
                  hint: 'Your answer',
                  validator: _required,
                ),
                const SizedBox(height: 14),
                const _FieldLabel('Contact Number*'),
                _PaccTextField(
                  fieldKey: const ValueKey('intake-contact'),
                  controller: contactNumberController,
                  hint: 'Your answer',
                  keyboardType: TextInputType.phone,
                  validator: _required,
                ),
                const SizedBox(height: 14),
                const _FieldLabel('Email Address*'),
                _PaccTextField(
                  fieldKey: const ValueKey('intake-email'),
                  controller: emailController,
                  hint: 'Your answer',
                  keyboardType: TextInputType.emailAddress,
                  validator: _emailRequired,
                ),
                const SizedBox(height: 14),
                const _FieldLabel('Facebook Account Name and Link*'),
                _PaccTextField(
                  fieldKey: const ValueKey('intake-facebook'),
                  controller: facebookController,
                  hint: 'Your answer',
                  validator: _required,
                ),
                const SizedBox(height: 14),
                if (assignedCollege != null && assignedCollege!.isNotEmpty) ...[
                  const _FieldLabel('College'),
                  InputDecorator(
                    key: const ValueKey('intake-college'),
                    decoration: _PaccDecor.readOnlyInput(
                      '',
                      suffixIcon: const Icon(
                        Icons.lock_outline,
                        size: 18,
                        color: Color(0xFF6F8185),
                      ),
                    ),
                    child: Text(
                      assignedCollege!,
                      style: _PaccText.input.copyWith(fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                _FieldLabel(courseLabel),
                _PaccTextField(
                  fieldKey: const ValueKey('intake-course'),
                  controller: courseController,
                  hint: courseHint,
                  readOnly: courseAutoAssigned,
                  enabled: !courseAutoAssigned,
                  maxLines: courseAutoAssigned ? null : 1,
                  helperText: courseAutoAssigned
                      ? 'Automatically assigned from your profile'
                      : null,
                  suffixIcon: courseAutoAssigned
                      ? const Icon(
                          Icons.lock_outline,
                          size: 18,
                          color: Color(0xFF6F8185),
                        )
                      : null,
                  validator: _required,
                ),
                if (showYearLevel) ...[
                  const SizedBox(height: 14),
                  _RadioGroup(
                    label: 'Year Level*',
                    value: yearLevel,
                    options: const [
                      'First Year',
                      'Second Year',
                      'Third Year',
                      'Fourth Year',
                      'Fifth Year',
                      'Irregular',
                    ],
                    onChanged: onYearLevelChanged,
                  ),
                ],
              ],
            ),
          ),
          if (!isPersonal) _FormSection(
            number: 2,
            title: 'Counseling Details',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _RadioGroup(
                  label: 'Preferred Contact Method*',
                  value: preferredContactMethod,
                  options: const [
                    'Phone',
                    'Email',
                    'Facebook Messenger',
                    'Other',
                  ],
                  onChanged: onPreferredContactMethodChanged,
                ),
                const SizedBox(height: 18),
                _RadioGroup(
                  label: 'Have you ever been in therapy before?*',
                  value: therapyBefore,
                  options: const ['Yes', 'No'],
                  onChanged: onTherapyBeforeChanged,
                ),
                const SizedBox(height: 18),
                const _FieldLabel('What brings you to seek help?*'),
                const Text(
                  'Please tell in your own words what brings you to seek help.',
                  style: _PaccText.muted,
                ),
                const SizedBox(height: 8),
                _PaccTextField(
                  fieldKey: const ValueKey('intake-concern'),
                  controller: concernController,
                  hint: 'Share what you are experiencing...',
                  maxLines: 5,
                  validator: _required,
                ),
                const SizedBox(height: 14),
                const _FieldLabel('Best Time to Contact You*'),
                _BestTimeField(
                  value: bestTime,
                  onChanged: onBestTimeChanged,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

        ],
      ),
    );
  }

  static String? _required(String? value) {
    return value == null || value.trim().isEmpty ? 'Required' : null;
  }

  static String? _emailRequired(String? value) {
    final required = _required(value);
    if (required != null) return required;
    return value!.contains('@') ? null : 'Enter a valid email';
  }
}

class _BestTimeField extends FormField<BestContactTime> {
  _BestTimeField({
    required BestContactTime value,
    required ValueChanged<BestContactTime> onChanged,
  }) : super(
         initialValue: value,
         validator: (value) => value?.isValidRange == true
             ? null
             : 'End time must be after the start time.',
         builder: (field) {
           final current = field.value ?? BestContactTime.defaults;

           void update(BestContactTime next) {
             field.didChange(next);
             onChanged(next);
           }

           Future<void> pickTime(BuildContext context, bool isStart) async {
             final before = field.value ?? BestContactTime.defaults;
             final selected = await showTimePicker(
               context: context,
               initialTime: isStart ? before.start : before.end,
             );
             if (selected == null || !field.mounted) return;
             final latest = field.value ?? BestContactTime.defaults;
             update(
               BestContactTime(
                 days: latest.days,
                 start: isStart ? selected : latest.start,
                 end: isStart ? latest.end : selected,
               ),
             );
           }

           return Column(
             crossAxisAlignment: CrossAxisAlignment.start,
             children: [
               Wrap(
                 spacing: 8,
                 runSpacing: 8,
                 children: [
                   for (final days in BestContactTimeDays.values)
                     ChoiceChip(
                       key: Key('best-time-days-${days.name}'),
                       label: Text(days.label),
                       selected: current.days == days,
                       onSelected: (_) => update(
                         BestContactTime(
                           days: days,
                           start: current.start,
                           end: current.end,
                         ),
                       ),
                     ),
                 ],
               ),
               const SizedBox(height: 12),
               Row(
                 children: [
                   for (final isStart in [true, false]) ...[
                     if (!isStart) const SizedBox(width: 8),
                     Expanded(
                       child: OutlinedButton.icon(
                         key: Key(
                           isStart ? 'best-time-start' : 'best-time-end',
                         ),
                         onPressed: () => pickTime(field.context, isStart),
                         icon: const Icon(Icons.schedule, size: 18),
                         label: Column(
                           mainAxisSize: MainAxisSize.min,
                           crossAxisAlignment: CrossAxisAlignment.start,
                           children: [
                             Text(isStart ? 'From' : 'To'),
                             Text(
                               MaterialLocalizations.of(
                                 field.context,
                               ).formatTimeOfDay(
                                 isStart ? current.start : current.end,
                                 alwaysUse24HourFormat: MediaQuery.of(
                                   field.context,
                                 ).alwaysUse24HourFormat,
                               ),
                             ),
                           ],
                         ),
                       ),
                     ),
                   ],
                 ],
               ),
               if (field.hasError)
                 Padding(
                   padding: const EdgeInsets.only(top: 8),
                   child: Text(
                     field.errorText!,
                     style: TextStyle(
                       color: Theme.of(field.context).colorScheme.error,
                     ),
                   ),
                 ),
             ],
           );
         },
       );
}

class _FormSection extends StatelessWidget {
  const _FormSection({
    required this.number,
    required this.title,
    required this.child,
  });

  final int number;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

class _BookingReviewView extends StatelessWidget {
  const _BookingReviewView({
    super.key,
    required this.selectedDate,
    required this.selectedTime,
    required this.fullName,
    required this.age,
    required this.sex,
    required this.address,
    required this.contactNumber,
    required this.email,
    required this.facebook,
    required this.college,
    required this.course,
    required this.courseLabel,
    required this.yearLevel,
    required this.showYearLevel,
    required this.preferredContactMethod,
    required this.therapyBefore,
    required this.concern,
    required this.bestTime,
    required this.isSaving,
    required this.onBack,
    required this.onEditPersonal,
    required this.onEditCounseling,
    required this.onEditSchedule,
    required this.onConfirm,
  });

  final DateTime? selectedDate;
  final String? selectedTime;
  final String fullName;
  final String age;
  final String? sex;
  final String address;
  final String contactNumber;
  final String email;
  final String facebook;
  final String? college;
  final String? course;
  final String courseLabel;
  final String? yearLevel;
  final bool showYearLevel;
  final String? preferredContactMethod;
  final String? therapyBefore;
  final String concern;
  final String bestTime;
  final bool isSaving;
  final VoidCallback onBack;
  final VoidCallback onEditPersonal;
  final VoidCallback onEditCounseling;
  final VoidCallback onEditSchedule;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final date = selectedDate == null
        ? 'Not selected'
        : _formatFullDate(selectedDate!);
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('One last look', style: AppointmentVisuals.title),
        const SizedBox(height: 8),
        const Text(
          'Check your information before sending this appointment request.',
          style: _PaccText.body,
        ),
        const SizedBox(height: 18),
        _ReviewSection(
          title: 'Personal Information',
          onEdit: onEditPersonal,
          isSaving: isSaving,
          children: [
            _ReviewInfoRow(Icons.badge_outlined, 'Full name', fullName),
            _ReviewInfoRow(Icons.cake_outlined, 'Age', age),
            _ReviewInfoRow(Icons.person_outline, 'Sex', sex ?? 'Not provided'),
            _ReviewInfoRow(Icons.home_outlined, 'Address', address),
            _ReviewInfoRow(Icons.phone_outlined, 'Contact', contactNumber),
            _ReviewInfoRow(Icons.email_outlined, 'Email', email),
            _ReviewInfoRow(Icons.link_outlined, 'Facebook', facebook),
            if (college != null && college!.isNotEmpty)
              _ReviewInfoRow(Icons.account_balance_outlined, 'College', college!),
            _ReviewInfoRow(
              Icons.school_outlined,
              courseLabel,
              course == null || course!.isEmpty ? 'Not provided' : course!,
            ),
            if (showYearLevel)
              _ReviewInfoRow(
                Icons.layers_outlined,
                'Year level',
                yearLevel ?? 'Not provided',
              ),
          ],
        ),
        const SizedBox(height: 16),
        _ReviewSection(
          title: 'Counseling Details',
          onEdit: onEditCounseling,
          isSaving: isSaving,
          children: [
            _ReviewInfoRow(Icons.contact_phone_outlined, 'Preferred contact',
                preferredContactMethod ?? 'Not provided'),
            _ReviewInfoRow(Icons.history_outlined, 'Prior therapy',
                therapyBefore ?? 'Not provided'),
            _ReviewInfoRow(Icons.schedule_outlined, 'Best contact time', bestTime),
            const Divider(height: 24),
            const Text('What brings you to seek help?', style: _PaccText.cardTitle),
            const SizedBox(height: 8),
            Text(concern, style: _PaccText.body),
          ],
        ),
        const SizedBox(height: 16),
        _ReviewSection(
          title: 'Schedule',
          onEdit: onEditSchedule,
          isSaving: isSaving,
          children: [
            _ReviewInfoRow(Icons.calendar_today_outlined, 'Date', date),
            _ReviewInfoRow(Icons.schedule_outlined, 'Time',
                selectedTime == null ? 'Not selected' : '$selectedTime (PHT)'),
            const _ReviewInfoRow(
              Icons.place_outlined,
              'Location',
              'PACC Office, 2nd Floor, Main Building',
            ),
            const _ReviewInfoRow(
              Icons.person_outline,
              'Counselor',
              'To be assigned',
            ),
          ],
        ),
        const SizedBox(height: 22),

      ],
    );
  }
}

class _ReviewSection extends StatelessWidget {
  const _ReviewSection({
    required this.title,
    required this.children,
    required this.onEdit,
    required this.isSaving,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback onEdit;
  final bool isSaving;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      decoration: _PaccDecor.card(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: _PaccText.title)),
              Tooltip(
                message: 'Edit $title',
                child: TextButton.icon(
                  onPressed: isSaving ? null : onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(64, 48),
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 16),
          ...children,
        ],
      ),
    );
  }
}

class _BookingStepper extends StatelessWidget {
  const _BookingStepper({required this.step});

  final _PaccAppointmentStep step;

  @override
  Widget build(BuildContext context) {
    final active = switch (step) {
      _PaccAppointmentStep.intake => 0,
      _PaccAppointmentStep.counseling => 1,
      _PaccAppointmentStep.calendar || _PaccAppointmentStep.time => 2,
      _PaccAppointmentStep.review || _PaccAppointmentStep.confirmation => 3,
    };
    const labels = ['Your information', 'Counseling details', 'Date & time', 'Review'];
    return Semantics(
      label: 'Booking progress: step ${active + 1} of 4',
      child: Column(children: [
        Row(children: [
          Expanded(child: Text('Step ${active + 1} of 4', style: _PaccText.muted)),
          Flexible(child: Text(labels[active], textAlign: TextAlign.end, style: _PaccText.muted)),
        ]),
        const SizedBox(height: 10),
        LinearProgressIndicator(value: (active + 1) / 4, minHeight: 3,
          color: _PaccColors.sunButton, backgroundColor: const Color(0xFFE1E7E3)),
      ]),
    );
  }
}

class _ReviewInfoRow extends StatelessWidget {
  const _ReviewInfoRow(this.icon, this.label, this.value);

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: LayoutBuilder(builder: (context, constraints) {
      final labelText = Text(label, style: AppointmentVisuals.body.copyWith(fontSize: 12));
      if (constraints.maxWidth < 260 || MediaQuery.textScalerOf(context).scale(13) > 19) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [labelText, const SizedBox(height: 4), Text(value, style: AppointmentVisuals.body.copyWith(color: AppointmentVisuals.ink, fontWeight: FontWeight.w700))]);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 2, child: labelText), const SizedBox(width: 12), Expanded(flex: 3, child: Text(value, textAlign: TextAlign.end, style: const TextStyle(color: AppointmentVisuals.ink, fontSize: 13, height: 1.5, fontWeight: FontWeight.w700)))]);
    }),
  );
}

class _ConfirmationView extends StatelessWidget {
  const _ConfirmationView({
    super.key,
    required this.selectedDate,
    required this.selectedTime,
    required this.onReturn,
  });

  final DateTime? selectedDate;
  final String? selectedTime;
  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: key,
      alignment: Alignment.center,
      padding: const EdgeInsets.only(top: 24),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(24, 34, 24, 30),
        decoration: BoxDecoration(
          color: _PaccColors.background,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 104,
              height: 104,
              decoration: BoxDecoration(
                // Primary-derived tint, matching AppointmentVisuals'
                // confirmedSurface. The check icon on it stays at 4.2:1.
                color: Color.alphaBlend(
                  AppColors.primary.withValues(alpha: .12),
                  const Color(0xFFFFFFFF),
                ),
                shape: BoxShape.circle,
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x08000000),
                    blurRadius: 6,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: const Icon(Icons.check, size: 48, color: AppColors.primary),
            ),
            const SizedBox(height: 22),
            const Text(
              'Your request has been sent',
              style: _PaccText.confirmTitle,
            ),
            const SizedBox(height: 8),
            const Text('Awaiting confirmation', style: _PaccText.subtitle),
            const SizedBox(height: 8),
            const Text('Philippine Time (PHT)', style: _PaccText.body),
            const SizedBox(height: 12),
            const Text(
              "Your appointment request has been sent to PACC Counseling. We'll notify you once your schedule has been confirmed.",
              textAlign: TextAlign.center,
              style: _PaccText.body,
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: _PaccDecor.card(radius: 16),
              child: Column(
                children: [
                  _DetailLine(
                    icon: Icons.calendar_today_outlined,
                    text: selectedDate == null
                        ? ''
                        : _formatFullDate(selectedDate!),
                  ),
                  _DetailLine(
                    icon: Icons.schedule_outlined,
                    text: selectedTime ?? '',
                  ),
                  const _DetailLine(
                    icon: Icons.place_outlined,
                    text: 'PACC Office, 2nd Floor, Main Building',
                  ),
                  const _DetailLine(
                    icon: Icons.person_outline,
                    text: 'Counselor: To be assigned',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(label, style: _PaccText.cardTitle),
    );
  }
}

class _PaccTextField extends StatelessWidget {
  const _PaccTextField({
    required this.controller,
    required this.hint,
    this.fieldKey,
    this.validator,
    this.keyboardType,
    this.maxLines = 1,
    this.readOnly = false,
    this.enabled = true,
    this.helperText,
    this.suffixIcon,
  });

  final TextEditingController controller;
  final String hint;
  final Key? fieldKey;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final int? maxLines;
  final bool readOnly;
  final bool enabled;
  final String? helperText;
  final Widget? suffixIcon;

  @override
  Widget build(BuildContext context) {
    final isLocked = readOnly || !enabled;
    return TextFormField(
      key: fieldKey,
      controller: controller,
      keyboardType: keyboardType,
      readOnly: readOnly,
      enabled: enabled,
      minLines: maxLines == null ? 1 : null,
      maxLines: maxLines,
      textInputAction:
          (maxLines == null || maxLines! > 1)
              ? TextInputAction.newline
              : TextInputAction.next,
      style: _PaccText.input.copyWith(fontSize: 14),
      decoration: (isLocked
              ? _PaccDecor.readOnlyInput(
                  hint,
                  helperText: helperText,
                  suffixIcon: suffixIcon,
                )
              : _PaccDecor.input(hint).copyWith(
                  helperText: helperText,
                  suffixIcon: suffixIcon,
                ))
          .copyWith(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 17,
            ),
          ),
      validator: validator,
    );
  }
}

class _RadioGroup extends StatelessWidget {
  const _RadioGroup({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final List<String> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      initialValue: value,
      validator: (_) => value == null ? 'Required' : null,
      builder: (field) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: _PaccText.cardTitle),
            const SizedBox(height: 6),
            LayoutBuilder(builder: (context, constraints) {
              final twoColumns = constraints.maxWidth >= 300 && MediaQuery.textScalerOf(context).scale(14) <= 20;
              return Wrap(spacing: 10, runSpacing: 10, children: [
                for (final option in options) SizedBox(
                  width: twoColumns ? (constraints.maxWidth - 10) / 2 : constraints.maxWidth,
                  child: Semantics(
                    button: true, checked: value == option, inMutuallyExclusiveGroup: true,
                    child: Material(
                      color: value == option ? const Color(0xFFFFF3D7) : Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: value == option ? AppointmentVisuals.gold : AppointmentVisuals.line)),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () { onChanged(option); field.didChange(option); },
                        child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          child: Row(children: [_ChoiceCircle(selected: value == option), const SizedBox(width: 8), Expanded(child: Text(option, style: _PaccText.body))]),
                        )),
                      ),
                    ),
                  ),
                ),
              ]);
            }),
            if (field.hasError)
              Padding(
                padding: const EdgeInsets.only(left: 12, top: 2),
                child: Text(
                  field.errorText!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ChoiceCircle extends StatelessWidget {
  const _ChoiceCircle({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.black87, width: 1.2),
      ),
      child: selected
          ? Center(
              child: Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(
                  color: _PaccColors.sunButton,
                  shape: BoxShape.circle,
                ),
              ),
            )
          : null,
    );
  }
}

class _YellowButton extends StatelessWidget {
  const _YellowButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: _PaccColors.sunButton,
      borderRadius: BorderRadius.circular(999),
      elevation: 1,
      shadowColor: const Color(0x33000000),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
          child: Center(
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.black,
                fontSize: 12,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallYellowButton extends StatelessWidget {
  const _SmallYellowButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFFD45B),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
          height: 34,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: _PaccText.smallButton),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.icon,
    required this.onTap,
    required this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 4,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(icon, color: Colors.black),
          ),
        ),
      ),
    );
  }
}

class _WeekdayLabel extends StatelessWidget {
  const _WeekdayLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Center(child: Text(label, style: _PaccText.tinyBold)),
    );
  }
}

class _CalendarDayButton extends StatelessWidget {
  const _CalendarDayButton({
    required this.day,
    required this.selected,
    required this.suggested,
    required this.enabled,
    required this.onTap,
  });

  final int day;
  final bool selected;
  final bool suggested;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = !enabled
        ? const Color(0xFFE8E4DA)
        : selected
        ? _PaccColors.sunButton
        : suggested
        ? const Color(0xFFFFE58B)
        : Colors.white;
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: enabled ? onTap : null,
        child: Center(
          child: Text(
            '$day',
            style: _PaccText.tinyBold.copyWith(
              color: enabled ? Colors.black : const Color(0xFF9A9488),
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.black),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: _PaccText.body)),
        ],
      ),
    );
  }
}

enum _PaccAppointmentTab { myAppointments, appointNew }

enum _PaccAppointmentStep { calendar, time, intake, counseling, review, confirmation }

class _PaccColors {
  const _PaccColors._();

  static const background = Color(0xFFF7F8F4);
  static const sunButton = Color(0xFFF8BF3C);
}

class _PaccText {
  const _PaccText._();

  static const title = TextStyle(
    color: Color(0xFF172C35),
    fontSize: 16,
    fontWeight: FontWeight.w900,
  );

  static const subtitle = TextStyle(
    color: Color(0xFF172C35),
    fontSize: 15,
    fontWeight: FontWeight.w500,
  );

  static const monthTitle = TextStyle(
    color: Color(0xFF172C35),
    fontSize: 16,
    fontWeight: FontWeight.w900,
  );

  static const confirmTitle = TextStyle(
    color: Color(0xFF172C35),
    fontSize: 19,
    fontWeight: FontWeight.w900,
  );

  static const cardTitleLarge = TextStyle(
    color: Color(0xFF172C35),
    fontSize: 16,
    fontWeight: FontWeight.w900,
  );

  static const cardTitle = TextStyle(
    color: Color(0xFF172C35),
    fontSize: 13,
    fontWeight: FontWeight.w900,
  );

  static const body = TextStyle(
    color: Color(0xFF172C35),
    fontSize: 14,
    height: 1.35,
    fontWeight: FontWeight.w500,
  );

  static const muted = TextStyle(
    color: Color(0xFF6F8185),
    fontSize: 14,
    height: 1.3,
    fontWeight: FontWeight.w600,
  );

  static const tinyBold = TextStyle(
    color: Color(0xFF172C35),
    fontSize: 11,
    fontWeight: FontWeight.w900,
  );

  static const smallButton = TextStyle(
    color: Color(0xFF172C35),
    fontSize: 14,
    fontWeight: FontWeight.w900,
  );

  static const input = TextStyle(
    color: Color(0xFF172C35),
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );

  static const inputHint = TextStyle(
    color: Color(0xFF9A927F),
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );
}

class _PaccDecor {
  const _PaccDecor._();

  static BoxDecoration card({
    Color color = Colors.white,
    Color? borderColor,
    double radius = 12,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor ?? const Color(0xFFE8E9E5)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x06000000),
          blurRadius: 6,
          offset: Offset(0, 6),
        ),
      ],
    );
  }

  static InputDecoration input(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: _PaccText.inputHint,
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE8E9E5)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE8E9E5)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _PaccColors.sunButton, width: 1.5),
      ),
    );
  }

  static InputDecoration readOnlyInput(
    String hint, {
    String? helperText,
    Widget? suffixIcon,
  }) {
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
      borderSide: BorderSide(color: Color(0xFFDDE2DB)),
    );
    return InputDecoration(
      hintText: hint.isEmpty ? null : hint,
      hintStyle: _PaccText.inputHint,
      helperText: helperText,
      helperStyle: _PaccText.muted.copyWith(fontSize: 12),
      suffixIcon: suffixIcon,
      isDense: true,
      filled: true,
      fillColor: const Color(0xFFF2F4EF),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      border: border,
      enabledBorder: border,
      disabledBorder: border,
      focusedBorder: border,
    );
  }
}

String _formatMonth(DateTime date) {
  return '${_monthName(date.month)} ${date.year}';
}

String _formatWeekdayMonthDay(DateTime date) {
  return '${_weekdayName(date.weekday)}, ${_monthName(date.month)} ${date.day}';
}

String _formatFullDate(DateTime date) {
  return '${_weekdayName(date.weekday)}, ${_monthName(date.month)} ${date.day}, ${date.year}';
}

String _monthName(int month) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return months[month - 1];
}

String _weekdayName(int weekday) {
  const weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  return weekdays[weekday - 1];
}

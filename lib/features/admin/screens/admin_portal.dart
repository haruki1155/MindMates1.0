import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

import 'counselor_messages_page.dart';
import '../../counseling/widgets/counselor_unread_badges.dart';

import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';

import '../../../core/utils/student_identity_formatter.dart';
import '../../../models/admin_inquiry_model.dart';
import '../../../models/appointment_model.dart';
import '../../../models/appointment_queue_item.dart';
import '../../../models/pacc_availability_model.dart';
import '../../../models/testing_service_schedule.dart';
import '../../../models/user_model.dart';
import '../../../models/profile_roles.dart';
import '../domain/admin_management_models.dart';
import '../domain/admin_status_presentation.dart';
import '../domain/inquiry_scope.dart';
import '../domain/portal_badge_seen_controller.dart';
import '../services/admin_unload_guard.dart';
import '../domain/appointment_workflow.dart';
import '../widgets/admin_status_badge.dart';
import '../../../repositories/admin_portal_repository.dart';
import '../../../repositories/appointment_repository.dart';
import '../../../repositories/pacc_availability_repository.dart';
import 'admin_assessment_results_page.dart';
import 'create_staff_account_page.dart';
import 'user_management_page.dart';
import 'profile_management_page.dart';
import 'academic_year_management_page.dart';
import 'report_generation_page.dart';
import 'admin_notifications_page.dart';
import 'admin_change_password_screen.dart';
import 'academic_structure_page.dart';
import 'admin_college_assignments_page.dart';
import 'counselor_assigned_colleges_page.dart';
import 'student_roster_page.dart';
import 'student_requirements_page.dart';
import 'admin_operations_dashboard.dart';
import '../../announcements/screens/manage_announcements_page.dart';
import '../../insights/screens/manage_insights_page.dart';
import 'activity_logs_page.dart';
import 'backup_data_page.dart';
import 'staff_operations_dashboard.dart';
import 'staff_appointments_page.dart';
import 'counselor_operations_dashboard.dart';
import 'counselor_workflow_page.dart';
import 'student_case_history_page.dart';
import '../../../services/inquiry_pdf_service.dart';
import '../../../services/firebase/firebase_error_message.dart';
import '../../counseling/widgets/student_personal_info_sheet.dart';
import '../theme/admin_theme.dart';
import '../widgets/appointment_approvals_panel.dart';
import '../widgets/inquiry_oversight.dart';
import '../widgets/inquiry_routing_panel.dart';
import '../widgets/testing_service_schedule_panel.dart';
import '../widgets/pacc_schedule_editor_widgets.dart';
import '../widgets/clinical_interview_widgets.dart';
import '../widgets/counselor_inquiry_workspace.dart';
import '../domain/session_evidence.dart';
import 'admin_testing_service_page.dart';
import 'forum_reports_page.dart';

const _yellow = AdminColors.accentStrong;
const _cream = AdminColors.canvas;
const _purple = AdminColors.accentSoft;

String _headerRoleLabel(AccessRole role) => switch (role) {
  AccessRole.admin => 'Administrator',
  AccessRole.counselor => 'Counselor',
  AccessRole.portalStaff => 'PACC Staff',
  AccessRole.appUser => 'Portal User',
};

enum AdminPortalPage {
  announcements,
  insightCatalog,
  dashboard,
  users,
  createAccount,
  studentRoster,
  studentRequirements,
  academicStructure,
  collegeAssignments,
  profiling,
  appointments,
  cases,
  followUps,
  reports,
  academicYear,
  notifications,
  availability,
  inquiries,
  forumReports,
  assessments,
  activityLogs,
  backupData,
  profile,
}

extension on AdminPortalPage {
  String get label => switch (this) {
    AdminPortalPage.announcements => 'Announcements',
    AdminPortalPage.insightCatalog => 'Insights Content',
    AdminPortalPage.dashboard => 'Dashboard',
    AdminPortalPage.users => 'User Management',
    AdminPortalPage.createAccount => 'Create Account',
    AdminPortalPage.studentRoster => 'Student Directory',
    AdminPortalPage.studentRequirements => 'Student Requirements',
    AdminPortalPage.academicStructure => 'Academic Structure',
    AdminPortalPage.collegeAssignments => 'College Assignments',
    AdminPortalPage.profiling => 'Profiling Management',
    AdminPortalPage.appointments => 'Appointments',
    AdminPortalPage.cases => 'My Cases',
    AdminPortalPage.followUps => 'Follow-ups',
    AdminPortalPage.reports => 'Reports',
    AdminPortalPage.academicYear => 'Academic Year',
    AdminPortalPage.notifications => 'Notifications',
    AdminPortalPage.availability => 'Schedule',
    AdminPortalPage.inquiries => 'Inquiries',
    AdminPortalPage.forumReports => 'Forum Reports',
    AdminPortalPage.assessments => 'Assessment',
    AdminPortalPage.activityLogs => 'Activity Logs',
    AdminPortalPage.backupData => 'Back-up Data',
    AdminPortalPage.profile => 'Profile',
  };

  String get workspaceLabel => switch (this) {
    AdminPortalPage.appointments => 'Appointments',
    AdminPortalPage.availability => 'Schedule',
    AdminPortalPage.reports => 'Reports',
    _ => label,
  };

  IconData get icon => switch (this) {
    AdminPortalPage.announcements => Icons.campaign_outlined,
    AdminPortalPage.insightCatalog => Icons.auto_stories_outlined,
    AdminPortalPage.dashboard => Icons.home_outlined,
    AdminPortalPage.users => Icons.group_outlined,
    AdminPortalPage.createAccount => Icons.person_add_alt_1_outlined,
    AdminPortalPage.studentRoster => Icons.school_outlined,
    AdminPortalPage.studentRequirements => Icons.checklist_outlined,
    AdminPortalPage.academicStructure => Icons.account_tree_outlined,
    AdminPortalPage.collegeAssignments => Icons.assignment_ind_outlined,
    AdminPortalPage.profiling => Icons.badge_outlined,
    AdminPortalPage.appointments => Icons.calendar_month_outlined,
    AdminPortalPage.cases => Icons.folder_shared_outlined,
    AdminPortalPage.followUps => Icons.task_alt_outlined,
    AdminPortalPage.reports => Icons.analytics_outlined,
    AdminPortalPage.academicYear => Icons.date_range_outlined,
    AdminPortalPage.notifications => Icons.notifications_outlined,
    AdminPortalPage.availability => Icons.storefront_outlined,
    AdminPortalPage.inquiries => Icons.chat_bubble_outline_rounded,
    AdminPortalPage.forumReports => Icons.flag_outlined,
    AdminPortalPage.assessments => Icons.assignment_outlined,
    AdminPortalPage.activityLogs => Icons.history_rounded,
    AdminPortalPage.backupData => Icons.backup_outlined,
    AdminPortalPage.profile => Icons.account_circle_outlined,
  };
}

Route<void> _adminAuthRoute(BuildContext context, Widget page) {
  final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  return PageRouteBuilder<void>(
    transitionDuration: reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 220),
    reverseTransitionDuration: reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 180),
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (_, animation, _, child) => reducedMotion
        ? child
        : FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
            child: child,
          ),
  );
}

class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key, this.repository});
  final AdminPortalRepository? repository;

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _schoolId = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;
  bool _passwordVisible = false;

  @override
  void dispose() {
    _schoolId.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_submitting) return;
    if (_schoolId.text.trim().isEmpty || _password.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your School ID and password.')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final repository = widget.repository ?? AdminPortalRepository();
      final access = await repository.signInStaff(
        schoolId: _schoolId.text,
        password: _password.text,
      );
      if (!mounted) return;
      if (!access.isGranted) {
        Navigator.of(context).pushReplacement(
          _adminAuthRoute(
            context,
            PortalAccessStatusScreen(
              repository: repository,
              evaluation: access,
            ),
          ),
        );
        return;
      }
      Navigator.of(context).pushReplacement(
        _adminAuthRoute(
          context,
          repository.mustChangePassword
              ? AdminChangePasswordScreen(repository: repository)
              : AdminPortalHome(repository: repository),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is FirebaseAuthException &&
                    const {
                      'invalid-credential',
                      'wrong-password',
                      'user-not-found',
                    }.contains(error.code)
                ? 'Email or password is incorrect.'
                : FirebaseErrorMessage.describe(
                    error,
                    fallback:
                        'We could not sign you in. Check your details and try again.',
                  ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: constraints.maxWidth < 520 ? 20 : 40,
            vertical: 32,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(constraints.maxWidth < 520 ? 24 : 40),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        'assets/images/APP LOGO/MindMate_LOGO.jpg',
                        height: 72,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.psychology_alt_rounded,
                          color: _yellow,
                          size: 62,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'MindMate',
                        style: TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Counseling Management System',
                        style: TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 34),
                      _LoginField(
                        label: 'Email',
                        hint: 'Enter your email address',
                        controller: _schoolId,
                      ),
                      const SizedBox(height: 14),
                      _LoginField(
                        label: 'Password',
                        hint: 'Enter your password',
                        obscure: !_passwordVisible,
                        controller: _password,
                        onSubmitted: (_) {
                          if (!_submitting) _signIn();
                        },
                        suffixIcon: IconButton(
                          tooltip: _passwordVisible
                              ? 'Hide password'
                              : 'Show password',
                          onPressed: () => setState(
                            () => _passwordVisible = !_passwordVisible,
                          ),
                          icon: Icon(
                            _passwordVisible
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _submitting ? null : _signIn,
                          child: AnimatedSwitcher(
                            duration:
                                (MediaQuery.maybeDisableAnimationsOf(context) ??
                                    false)
                                ? Duration.zero
                                : const Duration(milliseconds: 180),
                            child: _submitting
                                ? const Row(
                                    key: ValueKey('signing-in'),
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      ),
                                      SizedBox(width: 10),
                                      Text(
                                        'Signing in…',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  )
                                : const Text(
                                    'Sign in',
                                    key: ValueKey('sign-in'),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: _submitting ? null : _resetPassword,
                        child: const Text('Forgot password?'),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Need a Counselor or Staff account? Contact your PACC Administrator.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: AdminColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> _resetPassword() async {
    if (_schoolId.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your email address first.')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      await (widget.repository ?? AdminPortalRepository()).sendPasswordReset(
        _schoolId.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'If an account exists for that email, a secure password reset '
              'link has been sent.',
            ),
            duration: Duration(seconds: 7),
          ),
        );
      }
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              FirebaseErrorMessage.describe(
                error,
                fallback: 'Unable to send the reset email. Please try again.',
              ),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to send reset email.')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}

class _LoginField extends StatelessWidget {
  const _LoginField({
    required this.label,
    required this.hint,
    required this.controller,
    this.obscure = false,
    this.suffixIcon,
    this.onSubmitted,
  });
  final String label;
  final String hint;
  final TextEditingController controller;
  final bool obscure;
  final Widget? suffixIcon;
  final ValueChanged<String>? onSubmitted;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 7),
      TextField(
        controller: controller,
        obscureText: obscure,
        onSubmitted: onSubmitted,
        decoration: InputDecoration(
          hintText: hint,
          suffixIcon: suffixIcon,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(5)),
        ),
      ),
    ],
  );
}

class AdminPortalHome extends StatefulWidget {
  const AdminPortalHome({
    super.key,
    this.repository,
    this.registerUnload = registerUnloadGuard,
    this.removeUnload = removeUnloadGuard,
    this.counselorInboxController,
  });
  final AdminPortalRepository? repository;

  /// Browser tab-close guard seams; the defaults are no-ops off the web.
  final UnloadGuardRegistrar registerUnload;
  final UnloadGuardRemover removeUnload;
  final CounselorInboxUnreadController? counselorInboxController;

  @override
  State<AdminPortalHome> createState() => _AdminPortalHomeState();
}

class _AdminPortalHomeState extends State<AdminPortalHome> {
  late final AdminPortalRepository _repository =
      widget.repository ?? AdminPortalRepository();
  AdminPortalPage _page = AdminPortalPage.dashboard;
  CounselorInquirySection _initialInquirySection =
      CounselorInquirySection.messages;
  final _rosterLeaveGuard = StudentRosterLeaveGuard();
  bool _navCollapsed = false;
  bool _navigating = false;
  final ValueNotifier<int> _appointmentsBadgeNotifier = ValueNotifier<int>(0);
  final ValueNotifier<int> _inquiriesBadgeNotifier = ValueNotifier<int>(0);
  late final Stream<int> _appointmentsBadgeCount = _replayCountStream(
    _appointmentsBadgeNotifier,
  );
  late final Stream<int> _inquiriesActionableCount = _replayCountStream(
    _inquiriesBadgeNotifier,
  );
  PortalBadgeSeenController? _seenController;
  StreamSubscription<List<AppointmentModel>>? _appointmentsSub;
  StreamSubscription<List<AppointmentQueueItem>>? _queueAppointmentsSub;
  StreamSubscription<List<AdminInquiryModel>>? _inquiriesSub;
  List<AppointmentModel> _latestAppointments = const [];
  List<AppointmentQueueItem> _latestQueueAppointments = const [];
  List<AdminInquiryModel> _latestInquiries = const [];
  bool _disposed = false;
  final PaccScheduleEditorController _scheduleController =
      PaccScheduleEditorController();
  CounselorInboxUnreadController? _ownedCounselorInboxController;

  Object? _unloadHandle;

  static Stream<int> _replayCountStream(ValueNotifier<int> notifier) =>
      Stream<int>.multi((controller) {
        controller.add(notifier.value);
        void listener() {
          if (!controller.isClosed) {
            controller.add(notifier.value);
          }
        }

        notifier.addListener(listener);
        controller.onCancel = () => notifier.removeListener(listener);
      }, isBroadcast: true);

  bool get _isReadOnlyAppointmentsViewer =>
      _repository.isSuperAdmin ||
      _repository.currentAccessRole == AccessRole.admin ||
      _repository.currentAccessRole == AccessRole.portalStaff;

  bool get _isAdminInquiriesViewer =>
      _repository.isSuperAdmin ||
      _repository.currentAccessRole == AccessRole.admin;

  CounselorInboxUnreadController? get _activeCounselorInboxController {
    if (!canShowCounselorMessagingInInquiries(_repository.currentAccessRole)) {
      return null;
    }
    return widget.counselorInboxController ?? _ownedCounselorInboxController;
  }

  void _syncCounselorInboxController() {
    final isCounselor = canShowCounselorMessagingInInquiries(
      _repository.currentAccessRole,
    );
    if (!isCounselor || widget.counselorInboxController != null) {
      _ownedCounselorInboxController?.dispose();
      _ownedCounselorInboxController = null;
      return;
    }
    _ownedCounselorInboxController ??= CounselorInboxUnreadController();
  }

  void _initBadgeStreams() {
    _appointmentsSub?.cancel();
    _appointmentsSub = null;
    _queueAppointmentsSub?.cancel();
    _queueAppointmentsSub = null;
    _inquiriesSub?.cancel();
    _inquiriesSub = null;

    _seenController?.removeListener(_recomputeBadges);
    _seenController?.dispose();
    _seenController = PortalBadgeSeenController(
      userId: _repository.currentUserId,
    )..addListener(_recomputeBadges);

    _latestAppointments = const [];
    _latestQueueAppointments = const [];
    _latestInquiries = const [];

    final role = _repository.currentAccessRole;
    if (!_repository.isSuperAdmin && role == AccessRole.portalStaff) {
      try {
        _queueAppointmentsSub = _repository
            .watchPortalAppointmentQueue()
            .listen((items) {
              if (_disposed) return;
              _latestQueueAppointments = items;
              if (_page == AdminPortalPage.appointments) {
                _seenController?.markQueueAppointmentsSeen(items);
              }
              _recomputeBadges();
            }, onError: (_, _) {});
      } catch (_) {}
    } else {
      try {
        final stream = _repository.isSuperAdmin
            ? _repository.watchAppointments()
            : role == AccessRole.counselor
            ? _repository.watchMyAssignedAppointments()
            : _repository.watchAppointments();
        _appointmentsSub = stream.listen((items) {
          if (_disposed) return;
          _latestAppointments = items;
          if (_page == AdminPortalPage.appointments &&
              _isReadOnlyAppointmentsViewer) {
            _seenController?.markAppointmentsSeen(items);
          }
          _recomputeBadges();
        }, onError: (_, _) {});
      } catch (_) {}
    }

    try {
      final inqStream =
          (!_repository.isSuperAdmin &&
              _repository.currentAccessRole == AccessRole.portalStaff)
          ? _repository.watchInquiryStatuses()
          : _repository.watchInquiries();
      _inquiriesSub = inqStream.listen((items) {
        if (_disposed) return;
        _latestInquiries = items;
        _recomputeBadges();
      }, onError: (_, _) {});
    } catch (_) {}

    _recomputeBadges();
  }

  void _recomputeBadges() {
    if (_disposed) return;
    final seen = _seenController;
    final now = DateTime.now();
    final role = _repository.currentAccessRole;

    final int apptCount;
    if (!_repository.isSuperAdmin && role == AccessRole.portalStaff) {
      apptCount =
          seen?.countUnseenQueueAppointments(_latestQueueAppointments) ?? 0;
    } else if (_isReadOnlyAppointmentsViewer && seen != null) {
      apptCount = seen.countUnseenAppointments(_latestAppointments, now);
    } else {
      apptCount = _latestAppointments
          .where(
            (a) =>
                !a.isArchived &&
                classifyAppointment(a, now) == AppointmentQueue.needsAction,
          )
          .length;
    }

    final int inqCount;
    if (_isAdminInquiriesViewer && seen != null) {
      final visible = _latestInquiries.where(isAdminVisibleInquiry).toList();
      inqCount = seen.countUnseenInquiries(visible);
    } else {
      inqCount = _countActionableInquiries(_latestInquiries);
    }

    _appointmentsBadgeNotifier.value = apptCount;
    _inquiriesBadgeNotifier.value = inqCount;
  }

  static int _countActionableInquiries(List<AdminInquiryModel> items) => items
      .where(PortalBadgeSeenController.isActionableInquiry)
      .length;

  @override
  void initState() {
    super.initState();
    _initBadgeStreams();
    _syncCounselorInboxController();
    // Closing or refreshing the tab mid-import, or with slips still
    // undownloaded, loses plain codes that are never shown again.
    _unloadHandle = widget.registerUnload(
      () => _rosterLeaveGuard.hasUndownloadedCodes,
    );
  }

  @override
  void didUpdateWidget(covariant AdminPortalHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      _initBadgeStreams();
    }
    _syncCounselorInboxController();
  }

  @override
  void dispose() {
    _disposed = true;
    _appointmentsSub?.cancel();
    _queueAppointmentsSub?.cancel();
    _inquiriesSub?.cancel();
    _repository.disposeSharedStreams();
    _seenController?.removeListener(_recomputeBadges);
    _seenController?.dispose();
    _appointmentsBadgeNotifier.dispose();
    _inquiriesBadgeNotifier.dispose();
    _ownedCounselorInboxController?.dispose();
    _ownedCounselorInboxController = null;
    widget.removeUnload(_unloadHandle);
    _unloadHandle = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inboxController = _activeCounselorInboxController;
    final body = LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        final expandedNavWidth = constraints.maxWidth < 1120 ? 224.0 : 252.0;
        final sidebarWidth = _navCollapsed ? 76.0 : expandedNavWidth;
        final reducedMotion =
            MediaQuery.maybeDisableAnimationsOf(context) ?? false;
        return Scaffold(
          backgroundColor: _cream,
          drawer: compact
              ? Drawer(
                  child: PortalWorkspaceNavigation(
                    page: _page,
                    onChanged: _setPage,
                    compact: true,
                    accessRole: _repository.currentAccessRole,
                    isSuperAdmin: _repository.isSuperAdmin,
                    appointmentsBadgeStream: _appointmentsBadgeCount,
                    inquiriesBadgeStream: _inquiriesActionableCount,
                  ),
                )
              : null,
          body: Row(
            children: [
              if (!compact)
                AnimatedContainer(
                  duration: reducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  width: sidebarWidth,
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: AlignmentDirectional.topStart,
                      minWidth: sidebarWidth,
                      maxWidth: sidebarWidth,
                      child: PortalWorkspaceNavigation(
                        page: _page,
                        onChanged: _setPage,
                        collapsed: _navCollapsed,
                        accessRole: _repository.currentAccessRole,
                        isSuperAdmin: _repository.isSuperAdmin,
                        appointmentsBadgeStream: _appointmentsBadgeCount,
                        inquiriesBadgeStream: _inquiriesActionableCount,
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Column(
                  children: [
                    _PortalHeader(
                      compact: compact,
                      navCollapsed: _navCollapsed,
                      onMenuPressed: compact
                          ? null
                          : () =>
                                setState(() => _navCollapsed = !_navCollapsed),
                      page: _page,
                      repository: _repository,
                      confirmLeave: _rosterLeaveGuard.confirmLeave,
                    ),
                    Expanded(child: RepaintBoundary(child: _buildPage())),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    if (inboxController != null) {
      return CounselorInboxScope(notifier: inboxController, child: body);
    }
    return body;
  }

  Future<void> _setPage(
    AdminPortalPage page, {
    CounselorInquirySection inquirySection = CounselorInquirySection.messages,
  }) async {
    if (_navigating) return;
    _navigating = true;
    try {
      if (_page == AdminPortalPage.availability &&
          page != AdminPortalPage.availability &&
          !await _scheduleController.confirmLeave(context)) {
        return;
      }
      if (!mounted) return;
      if (_page == AdminPortalPage.studentRoster &&
          page != AdminPortalPage.studentRoster &&
          !await _rosterLeaveGuard.confirmLeave(context)) {
        return;
      }
      if (!mounted) {
        return;
      }
      Navigator.of(context).maybePop();
      if (mounted) {
        setState(() {
          _page = page;
          if (page == AdminPortalPage.inquiries) {
            _initialInquirySection = inquirySection;
          }
        });
        if (page == AdminPortalPage.appointments &&
            _isReadOnlyAppointmentsViewer) {
          _seenController?.markAppointmentsSeen(_latestAppointments);
          _seenController?.markQueueAppointmentsSeen(_latestQueueAppointments);
        }
      }
    } finally {
      _navigating = false;
    }
  }

  Widget _buildPage() => switch (_page) {
    AdminPortalPage.announcements =>
      _repository.currentAccessRole == AccessRole.portalStaff ||
              _repository.currentAccessRole == AccessRole.admin
          ? const ManageAnnouncementsPage()
          : const Center(
              child: Text('Staff or administrator access is required.'),
            ),
    // Mirrors isPortalAdmin() on insight_content writes in firestore.rules.
    AdminPortalPage.insightCatalog =>
      _repository.currentAccessRole == AccessRole.admin
          ? const ManageInsightsPage()
          : const Center(child: Text('Administrator access is required.')),
    AdminPortalPage.dashboard =>
      _repository.currentAccessRole == AccessRole.portalStaff
          ? StaffOperationsDashboardPage(
              repository: _repository,
              onNavigate: _setPage,
            )
          : _repository.currentAccessRole == AccessRole.counselor
          ? CounselorOperationsDashboardPage(
              repository: _repository,
              onNavigate: _setPage,
            )
          : AdminOperationsDashboardPage(
              repository: _repository,
              onNavigate: _setPage,
            ),
    AdminPortalPage.users => UserManagementPage(
      repository: _repository,
      onOpenAcademicStructure: () =>
          _setPage(AdminPortalPage.academicStructure),
      onOpenCreateAccount: () => _setPage(AdminPortalPage.createAccount),
    ),
    AdminPortalPage.createAccount => CreateStaffAccountPage(
      repository: _repository,
      onOpenUserManagement: () => _setPage(AdminPortalPage.users),
    ),
    AdminPortalPage.studentRoster => StudentRosterPage(
      leaveGuard: _rosterLeaveGuard,
    ),
    AdminPortalPage.studentRequirements => StudentRequirementsPage(
      isSuperAdmin: _repository.isSuperAdmin,
    ),
    AdminPortalPage.academicStructure => AcademicStructurePage(
      repository: _repository,
    ),
    AdminPortalPage.collegeAssignments =>
      _repository.isSuperAdmin
          ? AdminCollegeAssignmentsPage(repository: _repository)
          : _repository.currentAccessRole == AccessRole.counselor
          ? CounselorAssignedCollegesPage(repository: _repository)
          : const Center(
              child: Text('College assignments are unavailable for this role.'),
            ),
    AdminPortalPage.profiling => ProfileManagementPage(repository: _repository),
    AdminPortalPage.appointments =>
      _repository.currentAccessRole == AccessRole.portalStaff
          ? StaffAppointmentsPage(repository: _repository)
          : AdminAppointmentsPage(
              repository: _repository,
              onOpenAssessments:
                  _repository.currentAccessRole.canAccessClinicalData
                  ? () => _setPage(AdminPortalPage.assessments)
                  : null,
              seenController: _seenController,
            ),
    AdminPortalPage.cases => CounselorWorkflowPage(
      repository: _repository,
      mode: CounselorWorkflowMode.cases,
      onOpenAppointments: () => _setPage(AdminPortalPage.appointments),
      onModeChanged: (mode) => _setPage(
        mode == CounselorWorkflowMode.cases
            ? AdminPortalPage.cases
            : AdminPortalPage.followUps,
      ),
    ),
    AdminPortalPage.followUps => CounselorWorkflowPage(
      repository: _repository,
      mode: CounselorWorkflowMode.followUps,
      onOpenAppointments: () => _setPage(AdminPortalPage.appointments),
      onModeChanged: (mode) => _setPage(
        mode == CounselorWorkflowMode.cases
            ? AdminPortalPage.cases
            : AdminPortalPage.followUps,
      ),
    ),
    AdminPortalPage.reports => ReportGenerationPage(repository: _repository),
    AdminPortalPage.academicYear => AcademicYearManagementPage(
      repository: _repository,
    ),
    AdminPortalPage.notifications => AdminNotificationsPage(
      repository: _repository,
      onOpenAppointments: () => _setPage(AdminPortalPage.appointments),
      onOpenInquiries: () => _setPage(
        AdminPortalPage.inquiries,
        inquirySection: CounselorInquirySection.otherServices,
      ),
    ),
    AdminPortalPage.availability => _AvailabilityPage(
      repository: _repository,
      controller: _scheduleController,
    ),
    AdminPortalPage.inquiries => AdminInquiriesPage(
      repository: _repository,
      initialSection: _initialInquirySection,
      seenController: _seenController,
    ),
    AdminPortalPage.assessments => _AssessmentsPage(repository: _repository),
    AdminPortalPage.forumReports => const ForumReportsPage(),
    AdminPortalPage.activityLogs => ActivityLogsPage(repository: _repository),
    AdminPortalPage.backupData =>
      _repository.isSuperAdmin
          ? BackupDataPage(repository: _repository)
          : const Center(
              child: Text('Super-administrator access is required.'),
            ),
    AdminPortalPage.profile => _ProfilePage(repository: _repository),
  };
}

/// Schedule editing/navigation is reserved for counselors and administrators.
/// This controls portal navigation only; backend authorization remains unchanged.
bool canShowScheduleNavigation(AccessRole accessRole) =>
    accessRole == AccessRole.counselor || accessRole == AccessRole.admin;

/// Preserve the existing counselor-only chat access when moving its entry
/// point inside the Inquiries workspace. Admins retain the inquiry queue.
bool canShowCounselorMessagingInInquiries(AccessRole role) =>
    role == AccessRole.counselor;

class PortalWorkspaceNavigation extends StatelessWidget {
  const PortalWorkspaceNavigation({
    super.key,
    required this.page,
    required this.onChanged,
    this.compact = false,
    this.collapsed = false,
    this.accessRole = AccessRole.admin,
    this.isSuperAdmin = false,
    this.appointmentsBadgeStream,
    this.inquiriesBadgeStream,
  });
  final AdminPortalPage page;
  final ValueChanged<AdminPortalPage> onChanged;
  final bool compact;
  final bool collapsed;
  final AccessRole accessRole;
  final bool isSuperAdmin;
  final Stream<int>? appointmentsBadgeStream;
  final Stream<int>? inquiriesBadgeStream;

  bool _allowed(AdminPortalPage page) => switch (page) {
    AdminPortalPage.announcements =>
      accessRole == AccessRole.portalStaff || accessRole == AccessRole.admin,
    AdminPortalPage.insightCatalog => accessRole == AccessRole.admin,
    AdminPortalPage.users => isSuperAdmin,
    AdminPortalPage.createAccount => isSuperAdmin,
    AdminPortalPage.studentRoster => isSuperAdmin,
    AdminPortalPage.studentRequirements =>
      accessRole == AccessRole.counselor || isSuperAdmin,
    AdminPortalPage.academicStructure => isSuperAdmin,
    AdminPortalPage.collegeAssignments =>
      accessRole == AccessRole.counselor || isSuperAdmin,
    // Counselor case/profile access must come through an assigned-case
    // surface. The legacy organization-wide profiling screen is admin-only.
    AdminPortalPage.profiling => isSuperAdmin,
    AdminPortalPage.cases ||
    AdminPortalPage.followUps => accessRole == AccessRole.counselor,
    AdminPortalPage.reports =>
      accessRole == AccessRole.counselor || isSuperAdmin,
    AdminPortalPage.academicYear => accessRole == AccessRole.admin,
    // Notifications are opened from the persistent header bell instead of
    // duplicating the destination in the workspace navigation.
    AdminPortalPage.notifications => false,
    AdminPortalPage.assessments => accessRole.canAccessClinicalData,
    // Matches isAdmin() in firestore.rules, which gates forum moderation.
    AdminPortalPage.forumReports => accessRole.canAccessClinicalData,
    AdminPortalPage.activityLogs => isSuperAdmin,
    AdminPortalPage.backupData => isSuperAdmin,
    AdminPortalPage.inquiries =>
      accessRole == AccessRole.counselor ||
          accessRole == AccessRole.portalStaff ||
          accessRole == AccessRole.admin,
    AdminPortalPage.appointments =>
      accessRole.canUsePortal || accessRole == AccessRole.admin,
    AdminPortalPage.availability => canShowScheduleNavigation(accessRole),
    _ => accessRole.canUsePortal || accessRole == AccessRole.admin,
  };
  @override
  Widget build(BuildContext context) {
    final sections = <_NavSection>[
      const _NavSection('Overview', [AdminPortalPage.dashboard]),
      const _NavSection('Publishing', [
        AdminPortalPage.announcements,
        AdminPortalPage.insightCatalog,
      ]),
      const _NavSection('People', [
        AdminPortalPage.users,
        AdminPortalPage.createAccount,
        AdminPortalPage.studentRoster,
        AdminPortalPage.studentRequirements,
        AdminPortalPage.profiling,
        AdminPortalPage.academicStructure,
        AdminPortalPage.collegeAssignments,
      ]),
      const _NavSection('Counseling', [
        AdminPortalPage.appointments,
        AdminPortalPage.availability,
        AdminPortalPage.cases,
        AdminPortalPage.inquiries,
        AdminPortalPage.forumReports,
      ]),
      const _NavSection('Insights', [
        AdminPortalPage.assessments,
        AdminPortalPage.reports,
        AdminPortalPage.academicYear,
      ]),
      const _NavSection('System', [
        AdminPortalPage.activityLogs,
        AdminPortalPage.backupData,
        AdminPortalPage.profile,
      ]),
    ];
    return Material(
      color: AdminColors.surface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                collapsed ? 20 : 20,
                22,
                collapsed ? 20 : 20,
                18,
              ),
              child: Row(
                mainAxisAlignment: collapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AdminColors.accentSoft,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Icon(Icons.psychology_alt_outlined, size: 21),
                  ),
                  if (!collapsed) const SizedBox(width: 12),
                  if (!collapsed)
                    const Expanded(
                      child: Text(
                        'MindMate',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  if (compact)
                    IconButton(
                      tooltip: 'Close navigation',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            if (!collapsed)
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 22, 20, 8),
                child: Text(
                  'WORKSPACE',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AdminColors.muted,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
            if (collapsed) const SizedBox(height: 18),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final section in sections)
                      if (section.pages.any(_allowed)) ...[
                        if (!collapsed)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 16, 20, 5),
                            child: Text(
                              section.title.toUpperCase(),
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AdminColors.muted,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                        for (final item in section.pages.where(_allowed))
                          if (collapsed)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 3,
                              ),
                              child: Tooltip(
                                message: item.workspaceLabel,
                                child: Material(
                                  color: page == item
                                      ? AdminColors.accentSoft
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(9),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(9),
                                    onTap: () => onChanged(item),
                                    child: SizedBox(
                                      height: 46,
                                      child: Center(
                                        child:
                                            item == AdminPortalPage.inquiries ||
                                                item ==
                                                    AdminPortalPage.appointments
                                            ? Stack(
                                                clipBehavior: Clip.none,
                                                children: [
                                                  Icon(
                                                    item.icon,
                                                    color: page == item
                                                        ? AdminColors.ink
                                                        : AdminColors.muted,
                                                    size: 21,
                                                  ),
                                                  Positioned(
                                                    right: -9,
                                                    top: -7,
                                                    child: _WorkspaceNavBadge(
                                                      item: item,
                                                      accessRole: accessRole,
                                                      compact: true,
                                                      appointmentsBadgeStream:
                                                          appointmentsBadgeStream,
                                                      inquiriesBadgeStream:
                                                          inquiriesBadgeStream,
                                                    ),
                                                  ),
                                                ],
                                              )
                                            : Icon(
                                                item.icon,
                                                color: page == item
                                                    ? AdminColors.ink
                                                    : AdminColors.muted,
                                                size: 21,
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            )
                          else
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 2,
                              ),
                              child: ListTile(
                                dense: true,
                                minTileHeight: 46,
                                leading: Icon(
                                  item.icon,
                                  color: page == item
                                      ? AdminColors.ink
                                      : AdminColors.muted,
                                  size: 21,
                                ),
                                trailing:
                                    item == AdminPortalPage.inquiries ||
                                        item == AdminPortalPage.appointments
                                    ? _WorkspaceNavBadge(
                                        item: item,
                                        accessRole: accessRole,
                                        compact: false,
                                        appointmentsBadgeStream:
                                            appointmentsBadgeStream,
                                        inquiriesBadgeStream:
                                            inquiriesBadgeStream,
                                      )
                                    : null,
                                title: Text(
                                  item.workspaceLabel,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: AdminColors.ink,
                                    fontSize: 13,
                                  ),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                selected: page == item,
                                selectedTileColor: AdminColors.accentSoft,
                                onTap: () => onChanged(item),
                              ),
                            ),
                      ],
                  ],
                ),
              ),
            ),
            if (!collapsed)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Counseling Management System',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AdminColors.muted, fontSize: 11),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WorkspaceNavBadge extends StatelessWidget {
  const _WorkspaceNavBadge({
    required this.item,
    required this.accessRole,
    required this.compact,
    this.appointmentsBadgeStream,
    this.inquiriesBadgeStream,
  });

  final AdminPortalPage item;
  final AccessRole accessRole;
  final bool compact;
  final Stream<int>? appointmentsBadgeStream;
  final Stream<int>? inquiriesBadgeStream;

  @override
  Widget build(BuildContext context) {
    if (item == AdminPortalPage.appointments) {
      if (appointmentsBadgeStream == null) return const SizedBox.shrink();
      return StreamBuilder<int>(
        stream: appointmentsBadgeStream,
        builder: (context, snapshot) => UnreadCountBadge(
          key: const ValueKey('nav-badge-appointments'),
          count: snapshot.data ?? 0,
          compact: compact,
        ),
      );
    }
    if (item == AdminPortalPage.inquiries) {
      final controller = canShowCounselorMessagingInInquiries(accessRole)
          ? CounselorInboxScope.maybeOf(context)
          : null;
      Widget buildFromCount(int messageCount) => StreamBuilder<int>(
        stream: inquiriesBadgeStream,
        builder: (context, snapshot) {
          final inquiryCount = snapshot.data ?? 0;
          return UnreadCountBadge(
            key: const ValueKey('nav-badge-inquiries'),
            count: messageCount + inquiryCount,
            compact: compact,
          );
        },
      );
      if (controller == null) return buildFromCount(0);
      return AnimatedBuilder(
        animation: controller,
        builder: (context, _) => buildFromCount(controller.unreadCount()),
      );
    }
    return const SizedBox.shrink();
  }
}

class _NavSection {
  const _NavSection(this.title, this.pages);

  final String title;
  final List<AdminPortalPage> pages;
}

class _PortalHeader extends StatelessWidget {
  const _PortalHeader({
    required this.compact,
    required this.navCollapsed,
    required this.onMenuPressed,
    required this.page,
    required this.repository,
    required this.confirmLeave,
  });

  /// The roster leave guard: undownloaded activation codes or an import in
  /// flight must be confirmed before the session ends.
  final Future<bool> Function(BuildContext context) confirmLeave;
  final bool compact;
  final bool navCollapsed;
  final VoidCallback? onMenuPressed;
  final AdminPortalPage page;
  final AdminPortalRepository repository;
  @override
  Widget build(BuildContext context) {
    final showIdentity = MediaQuery.sizeOf(context).width >= 560;
    return Container(
      height: 72,
      padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 28),
      decoration: const BoxDecoration(
        color: AdminColors.surface,
        border: Border(bottom: BorderSide(color: AdminColors.border)),
      ),
      child: Row(
        children: [
          Builder(
            builder: (context) => IconButton(
              tooltip: compact
                  ? 'Open workspace'
                  : navCollapsed
                  ? 'Expand workspace'
                  : 'Collapse workspace',
              icon: const Icon(Icons.menu),
              onPressed: compact
                  ? () => Scaffold.of(context).openDrawer()
                  : onMenuPressed,
            ),
          ),
          if (compact) const SizedBox(width: 4),
          Text(
            page.label,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const Spacer(),
          if (showIdentity) _HeaderIdentity(repository: repository),
          if (showIdentity) const SizedBox(width: 10),
          _HeaderSignOutButton(
            repository: repository,
            confirmLeave: confirmLeave,
          ),
        ],
      ),
    );
  }
}

class _HeaderSignOutButton extends StatefulWidget {
  const _HeaderSignOutButton({
    required this.repository,
    required this.confirmLeave,
  });

  final AdminPortalRepository repository;
  final Future<bool> Function(BuildContext context) confirmLeave;

  @override
  State<_HeaderSignOutButton> createState() => _HeaderSignOutButtonState();
}

class _HeaderSignOutButtonState extends State<_HeaderSignOutButton> {
  bool _signingOut = false;

  Future<void> _handleSignOut() async {
    if (_signingOut) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Are you sure you want to sign out of the MindMate Admin Portal?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (!await widget.confirmLeave(context) || !mounted) return;
    setState(() => _signingOut = true);
    try {
      await widget.repository.signOut();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        _adminAuthRoute(
          context,
          AdminLoginScreen(repository: widget.repository),
        ),
        (_) => false,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            FirebaseErrorMessage.describe(
              error,
              fallback: 'Could not sign out right now. Please try again.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return AnimatedSwitcher(
      duration: reducedMotion
          ? Duration.zero
          : const Duration(milliseconds: 180),
      child: _signingOut
          ? const Padding(
              key: ValueKey('signing-out'),
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Signing out…',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AdminColors.muted,
                    ),
                  ),
                ],
              ),
            )
          : IconButton(
              key: const ValueKey('sign-out-button'),
              tooltip: 'Sign out',
              onPressed: _handleSignOut,
              icon: const Icon(Icons.logout),
            ),
    );
  }
}

class _HeaderIdentity extends StatefulWidget {
  const _HeaderIdentity({required this.repository});
  final AdminPortalRepository repository;

  @override
  State<_HeaderIdentity> createState() => _HeaderIdentityState();
}

class _HeaderIdentityState extends State<_HeaderIdentity> {
  String? _boundUid;
  Stream<Map<String, dynamic>?>? _profileStream;

  void _syncProfileStream() {
    final uid = widget.repository.currentAuthUser?.uid;
    if (_boundUid == uid && _profileStream != null) return;
    _boundUid = uid;
    _profileStream = uid == null
        ? null
        : widget.repository.watchOwnProfile(uid);
  }

  @override
  void initState() {
    super.initState();
    _syncProfileStream();
  }

  @override
  void didUpdateWidget(covariant _HeaderIdentity oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.repository, oldWidget.repository) ||
        _boundUid != widget.repository.currentAuthUser?.uid) {
      _boundUid = null;
      _profileStream = null;
      _syncProfileStream();
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.repository.currentAuthUser;
    if (user == null) return const SizedBox.shrink();
    _syncProfileStream();
    return StreamBuilder<Map<String, dynamic>?>(
      stream: _profileStream,
      builder: (context, snapshot) {
        final data = snapshot.data ?? const <String, dynamic>{};
        final first = data['firstName']?.toString().trim() ?? '';
        final last = data['lastName']?.toString().trim() ?? '';
        final profileName = [
          first,
          last,
        ].where((part) => part.isNotEmpty).join(' ');
        final name = profileName.isNotEmpty
            ? profileName
            : (data['name']?.toString().trim().isNotEmpty == true
                  ? data['name'].toString().trim()
                  : user.displayName?.trim().isNotEmpty == true
                  ? user.displayName!.trim()
                  : 'Staff member');
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(name, style: const TextStyle(fontWeight: FontWeight.w900)),
            Text(
              _headerRoleLabel(widget.repository.currentAccessRole),
              style: const TextStyle(fontSize: 11, color: AdminColors.muted),
            ),
          ],
        );
      },
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final String title;
  final String subtitle;
  final Widget child;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      MediaQuery.sizeOf(context).width < 600 ? 16 : 28,
      28,
      MediaQuery.sizeOf(context).width < 600 ? 16 : 28,
      40,
    ),
    child: Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1680),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 20),
            child,
          ],
        ),
      ),
    ),
  );
}

class _UsersPage extends StatefulWidget {
  const _UsersPage({required this.repository});
  final AdminPortalRepository repository;
  @override
  State<_UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<_UsersPage> {
  String query = '';
  VerificationStatus? verificationFilter;
  late Stream<List<UserModel>> _usersStream;

  @override
  void initState() {
    super.initState();
    _usersStream = widget.repository.watchUsers();
  }

  @override
  void didUpdateWidget(covariant _UsersPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.repository, oldWidget.repository)) {
      _usersStream = widget.repository.watchUsers();
    }
  }

  @override
  Widget build(BuildContext context) => _Page(
    title: 'User Management',
    subtitle: 'Manage system users and staff accounts',
    child: StreamBuilder<List<UserModel>>(
      stream: _usersStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) return const _AccessPanel();
        final users = (snapshot.data ?? const <UserModel>[])
            .where(
              (u) =>
                  (u.displayName.toLowerCase().contains(query.toLowerCase()) ||
                      u.email.toLowerCase().contains(query.toLowerCase())) &&
                  (verificationFilter == null ||
                      u.verificationStatus == verificationFilter),
            )
            .toList();
        return Container(
          decoration: _box,
          child: Column(
            children: [
              if (widget.repository.currentAccessRole.canManageAccess)
                _RoleCorrectionQueue(repository: widget.repository),
              if (widget.repository.currentAccessRole.canManageAccess)
                _OrganizationDirectoryPanel(repository: widget.repository),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setState(() => query = v),
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Search users...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    DropdownButton<VerificationStatus?>(
                      value: verificationFilter,
                      hint: const Text('All verification states'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('All')),
                        ...VerificationStatus.values.map(
                          (status) => DropdownMenuItem(
                            value: status,
                            child: Text(status.label),
                          ),
                        ),
                      ],
                      onChanged: (value) =>
                          setState(() => verificationFilter = value),
                    ),
                  ],
                ),
              ),
              _ResponsiveTable(
                columns: const [
                  'Name',
                  'Contact',
                  'Role',
                  'Account',
                  'Department',
                  'College / Course',
                  'Status',
                  'Last Active',
                  'Join Date',
                  'Actions',
                ],
                rows: users
                    .map(
                      (u) => [
                        u.displayName,
                        formatStudentIdentifier(
                          studentNumber: u.schoolId,
                          email: u.email,
                        ),
                        _Tag(label: u.roleLabel, color: _purple),
                        _Tag(
                          label: u.staffAccountStatus?.label ?? 'App user',
                          color:
                              u.staffAccountStatus ==
                                  StaffAccountStatus.approved
                              ? const Color(0xFF8DD78B)
                              : Colors.orange.shade200,
                        ),
                        u.department ?? '—',
                        u.course ?? '—',
                        _Tag(
                          label: u.verificationStatus.label,
                          color:
                              u.verificationStatus ==
                                  VerificationStatus.verified
                              ? const Color(0xFF8DD78B)
                              : Colors.orange.shade200,
                        ),
                        _date(u.lastActiveAt),
                        _date(u.createdAt),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Review verification',
                              onPressed: () => _reviewVerification(u),
                              icon: const Icon(
                                Icons.verified_user_outlined,
                                color: _yellow,
                              ),
                            ),
                            if (u.staffAccountStatus ==
                                    StaffAccountStatus.pending &&
                                widget
                                    .repository
                                    .currentAccessRole
                                    .canManageAccess)
                              IconButton(
                                tooltip: 'Review staff registration',
                                onPressed: () => _reviewStaff(u),
                                icon: const Icon(
                                  Icons.how_to_reg,
                                  color: Colors.green,
                                ),
                              ),
                            if ((u.staffAccountStatus ==
                                        StaffAccountStatus.approved ||
                                    u.staffAccountStatus ==
                                        StaffAccountStatus.disabled) &&
                                widget
                                    .repository
                                    .currentAccessRole
                                    .canManageAccess)
                              IconButton(
                                tooltip:
                                    u.staffAccountStatus ==
                                        StaffAccountStatus.disabled
                                    ? 'Enable account'
                                    : 'Disable account',
                                onPressed: () => _toggleStaff(u),
                                icon: Icon(
                                  u.staffAccountStatus ==
                                          StaffAccountStatus.disabled
                                      ? Icons.lock_open
                                      : Icons.block,
                                  color: Colors.red,
                                ),
                              ),
                            if (widget
                                .repository
                                .currentAccessRole
                                .canManageAccess)
                              IconButton(
                                tooltip: 'Manage portal access',
                                onPressed: () => _manageAccess(u),
                                icon: const Icon(
                                  Icons.admin_panel_settings_outlined,
                                ),
                              ),
                            if (u.staffAccountStatus != null &&
                                widget
                                    .repository
                                    .currentAccessRole
                                    .canManageAccess)
                              IconButton(
                                tooltip: 'View audit history',
                                onPressed: () => _showAudit(u),
                                icon: const Icon(Icons.history),
                              ),
                          ],
                        ),
                      ],
                    )
                    .toList(),
              ),
            ],
          ),
        );
      },
    ),
  );

  Future<void> _reviewVerification(UserModel user) async {
    var decision = VerificationStatus.verified;
    final reason = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Review ${user.displayName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<VerificationStatus>(
                initialValue: decision,
                items: const [
                  DropdownMenuItem(
                    value: VerificationStatus.verified,
                    child: Text('Verify'),
                  ),
                  DropdownMenuItem(
                    value: VerificationStatus.rejected,
                    child: Text('Reject'),
                  ),
                  DropdownMenuItem(
                    value: VerificationStatus.needsReview,
                    child: Text('Needs review'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setDialogState(() => decision = value);
                },
              ),
              TextField(
                controller: reason,
                decoration: const InputDecoration(labelText: 'Decision reason'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && reason.text.trim().length >= 3) {
      await widget.repository.reviewProfileVerification(
        userId: user.id,
        decision: decision,
        reason: reason.text,
      );
    }
    reason.dispose();
  }

  Future<void> _manageAccess(UserModel user) async {
    var access = user.accessRole;
    final reason = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Access for ${user.displayName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<AccessRole>(
                initialValue: access,
                items:
                    const [
                          AccessRole.appUser,
                          AccessRole.portalStaff,
                          AccessRole.counselor,
                        ]
                        .map(
                          (role) => DropdownMenuItem(
                            value: role,
                            child: Text(role.storedValue),
                          ),
                        )
                        .toList(),
                onChanged: (value) {
                  if (value != null) setDialogState(() => access = value);
                },
              ),
              TextField(
                controller: reason,
                decoration: const InputDecoration(labelText: 'Change reason'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    try {
      if (confirmed == true && reason.text.trim().length >= 3) {
        await widget.repository.assignAccessRole(
          userId: user.id,
          accessRole: access,
          reason: reason.text,
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              FirebaseErrorMessage.describe(
                error,
                fallback: 'Unable to update role. Try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      reason.dispose();
    }
  }

  Future<void> _reviewStaff(UserModel user) async {
    var role = AccessRole.portalStaff;
    var approve = true;
    final reason = TextEditingController(text: 'Staff registration reviewed');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('Review ${user.displayName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                value: approve,
                onChanged: (v) => setState(() => approve = v),
                title: Text(approve ? 'Approve' : 'Reject'),
              ),
              if (approve)
                DropdownButtonFormField<AccessRole>(
                  initialValue: role,
                  items: const [
                    DropdownMenuItem(
                      value: AccessRole.portalStaff,
                      child: Text('Portal Staff'),
                    ),
                    DropdownMenuItem(
                      value: AccessRole.counselor,
                      child: Text('Counselor'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => role = v);
                  },
                ),
              TextField(
                controller: reason,
                decoration: const InputDecoration(labelText: 'Reason'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    try {
      if (confirmed == true) {
        await widget.repository.reviewStaffRegistration(
          userId: user.id,
          approve: approve,
          accessRole: role,
          reason: reason.text,
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              FirebaseErrorMessage.describe(
                error,
                fallback: 'Unable to save staff review. Try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      reason.dispose();
    }
  }

  Future<void> _toggleStaff(UserModel user) async {
    final enable = user.staffAccountStatus == StaffAccountStatus.disabled;
    final reason = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${enable ? 'Enable' : 'Disable'} ${user.displayName}?'),
        content: TextField(
          controller: reason,
          decoration: const InputDecoration(labelText: 'Reason'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    try {
      if (confirmed == true && reason.text.trim().length >= 3) {
        await widget.repository.setStaffAccountEnabled(
          userId: user.id,
          enabled: enable,
          reason: reason.text,
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              FirebaseErrorMessage.describe(
                error,
                fallback: 'Unable to update staff account status. Try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      reason.dispose();
    }
  }

  Future<void> _showAudit(UserModel user) {
    final auditStream = widget.repository.watchAdminAudit(user.id);
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Audit history — ${user.displayName}'),
        content: SizedBox(
          width: 560,
          child: StreamBuilder<List<AdminAuditEvent>>(
            stream: auditStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Unable to load audit history.');
              }
              final events = snapshot.data ?? const [];
              if (events.isEmpty) {
                return const Text('No privileged changes recorded.');
              }
              return ListView.builder(
                shrinkWrap: true,
                itemCount: events.length,
                itemBuilder: (_, index) {
                  final event = events[index];
                  return ListTile(
                    title: Text(event.action),
                    subtitle: Text('${event.reason}\nActor: ${event.actorId}'),
                    trailing: Text(_date(event.createdAt)),
                  );
                },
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
  }
}

class _OrganizationDirectoryPanel extends StatefulWidget {
  const _OrganizationDirectoryPanel({required this.repository});
  final AdminPortalRepository repository;

  @override
  State<_OrganizationDirectoryPanel> createState() =>
      _OrganizationDirectoryPanelState();
}

class _OrganizationDirectoryPanelState
    extends State<_OrganizationDirectoryPanel> {
  late Stream<List<College>> _collegesStream;
  late Stream<List<Department>> _departmentsStream;
  late Stream<List<Course>> _coursesStream;

  @override
  void initState() {
    super.initState();
    _bindStreams();
  }

  void _bindStreams() {
    _collegesStream = widget.repository.watchColleges();
    _departmentsStream = widget.repository.watchDepartments();
    _coursesStream = widget.repository.watchCourses();
  }

  @override
  void didUpdateWidget(covariant _OrganizationDirectoryPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.repository, widget.repository)) {
      _bindStreams();
    }
  }

  AdminPortalRepository get repository => widget.repository;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: const Text(
      'Colleges, Departments & Courses',
      style: TextStyle(fontWeight: FontWeight.w800),
    ),
    children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: StreamBuilder<List<College>>(
          stream: _collegesStream,
          builder: (context, colleges) => StreamBuilder<List<Department>>(
            stream: _departmentsStream,
            builder: (context, departments) => StreamBuilder<List<Course>>(
              stream: _coursesStream,
              builder: (context, courses) => Column(
                children: [
                  _directoryRow(
                    context,
                    'college',
                    'Colleges',
                    colleges.data ?? const [],
                  ),
                  _directoryRow(
                    context,
                    'department',
                    'Departments',
                    departments.data ?? const [],
                    colleges: colleges.data ?? const [],
                  ),
                  _directoryRow(
                    context,
                    'course',
                    'Courses',
                    courses.data ?? const [],
                    colleges: colleges.data ?? const [],
                    departments: departments.data ?? const [],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _directoryRow(
    BuildContext context,
    String kind,
    String label,
    List<OrganizationRecord> records, {
    List<College> colleges = const [],
    List<Department> departments = const [],
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ListTile(
        title: Text(label),
        trailing: IconButton(
          icon: const Icon(Icons.add),
          onPressed: () =>
              _edit(context, kind, colleges, departments: departments),
        ),
      ),
      if (records.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text('No records'),
        ),
      Wrap(
        spacing: 8,
        children: records
            .map(
              (record) => ActionChip(
                avatar: Icon(
                  record.active ? Icons.check_circle : Icons.pause_circle,
                  size: 18,
                ),
                label: Text('${record.code}: ${record.name}'),
                onPressed: () => _edit(
                  context,
                  kind,
                  colleges,
                  departments: departments,
                  record: record,
                ),
              ),
            )
            .toList(),
      ),
      const SizedBox(height: 12),
    ],
  );

  Future<void> _edit(
    BuildContext context,
    String kind,
    List<College> colleges, {
    List<Department> departments = const [],
    OrganizationRecord? record,
  }) async {
    final name = TextEditingController(text: record?.name);
    final code = TextEditingController(text: record?.code);
    String? collegeId = record is Course
        ? record.collegeId
        : record is Department
        ? record.collegeId
        : null;
    String? departmentId = record is Course ? record.departmentId : null;
    var active = record?.active ?? true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('${record == null ? 'Add' : 'Edit'} $kind'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              TextField(
                controller: code,
                decoration: const InputDecoration(labelText: 'Code'),
              ),
              if (kind == 'course')
                DropdownButtonFormField<String>(
                  initialValue: collegeId,
                  decoration: const InputDecoration(labelText: 'College'),
                  items: colleges
                      .where((e) => e.active)
                      .map(
                        (e) =>
                            DropdownMenuItem(value: e.id, child: Text(e.name)),
                      )
                      .toList(),
                  onChanged: (v) => setState(() {
                    collegeId = v;
                    departmentId = null;
                  }),
                ),
              if (kind == 'department' || kind == 'course')
                DropdownButtonFormField<String>(
                  initialValue: kind == 'department' ? collegeId : departmentId,
                  decoration: InputDecoration(
                    labelText: kind == 'department' ? 'College' : 'Department',
                  ),
                  items:
                      (kind == 'department'
                              ? colleges
                                    .where((e) => e.active)
                                    .map(
                                      (e) => DropdownMenuItem(
                                        value: e.id,
                                        child: Text(e.name),
                                      ),
                                    )
                              : departments
                                    .where(
                                      (e) =>
                                          e.active && e.collegeId == collegeId,
                                    )
                                    .map(
                                      (e) => DropdownMenuItem(
                                        value: e.id,
                                        child: Text(e.name),
                                      ),
                                    ))
                          .toList(),
                  onChanged: (v) => setState(() {
                    if (kind == 'department') {
                      collegeId = v;
                    } else {
                      departmentId = v;
                    }
                  }),
                ),
              SwitchListTile(
                value: active,
                onChanged: (v) => setState(() => active = v),
                title: const Text('Active'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true &&
        name.text.trim().length >= 2 &&
        code.text.trim().isNotEmpty &&
        (kind == 'college' || collegeId != null) &&
        (kind != 'course' || departmentId != null)) {
      await repository.saveOrganizationRecord(
        kind: kind,
        id: record?.id,
        name: name.text,
        code: code.text,
        active: active,
        collegeId: collegeId ?? '',
        departmentId: departmentId ?? '',
      );
    }
    name.dispose();
    code.dispose();
  }
}

class _RoleCorrectionQueue extends StatefulWidget {
  const _RoleCorrectionQueue({required this.repository});
  final AdminPortalRepository repository;

  @override
  State<_RoleCorrectionQueue> createState() => _RoleCorrectionQueueState();
}

class _RoleCorrectionQueueState extends State<_RoleCorrectionQueue> {
  final Set<String> _reviewingIds = <String>{};
  late Stream<List<AdminRoleCorrectionRequest>> _requestsStream;

  @override
  void initState() {
    super.initState();
    _requestsStream = widget.repository.watchRoleCorrectionRequests();
  }

  @override
  void didUpdateWidget(covariant _RoleCorrectionQueue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.repository, oldWidget.repository)) {
      _requestsStream = widget.repository.watchRoleCorrectionRequests();
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<List<AdminRoleCorrectionRequest>>(
    stream: _requestsStream,
    builder: (context, snapshot) {
      final requests = snapshot.data ?? const <AdminRoleCorrectionRequest>[];
      if (requests.isEmpty) return const SizedBox.shrink();
      return ExpansionTile(
        initiallyExpanded: true,
        title: Text('Role correction requests (${requests.length})'),
        children: requests
            .map(
              (request) => ListTile(
                title: Text(
                  '${request.currentRole} → ${request.requestedRole}',
                ),
                subtitle: Text(request.reason),
                trailing: Wrap(
                  children: [
                    TextButton(
                      onPressed: _reviewingIds.contains(request.id)
                          ? null
                          : () => _review(context, request, false),
                      child: Text(
                        _reviewingIds.contains(request.id)
                            ? 'Processing…'
                            : 'Reject',
                      ),
                    ),
                    FilledButton(
                      onPressed: _reviewingIds.contains(request.id)
                          ? null
                          : () => _review(context, request, true),
                      child: _reviewingIds.contains(request.id)
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Approve'),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      );
    },
  );

  Future<void> _review(
    BuildContext context,
    AdminRoleCorrectionRequest request,
    bool approve,
  ) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          approve ? 'Approve role correction' : 'Reject role correction',
        ),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Decision reason'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed == true && controller.text.trim().length >= 3) {
      if (_reviewingIds.contains(request.id)) {
        controller.dispose();
        return;
      }
      setState(() => _reviewingIds.add(request.id));
      try {
        await widget.repository.reviewRoleCorrection(
          requestId: request.id,
          approve: approve,
          reason: controller.text,
        );
      } catch (error) {
        if (mounted && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                FirebaseErrorMessage.describe(
                  error,
                  fallback: 'Unable to review the role correction.',
                ),
              ),
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _reviewingIds.remove(request.id));
      }
    }
    controller.dispose();
  }
}

class AdminAppointmentsPage extends StatefulWidget {
  const AdminAppointmentsPage({
    super.key,
    required this.repository,
    required this.onOpenAssessments,
    this.seenController,
  });
  final AdminPortalRepository repository;
  final VoidCallback? onOpenAssessments;
  final PortalBadgeSeenController? seenController;
  @override
  State<AdminAppointmentsPage> createState() => _AppointmentsPageState();
}

class _AppointmentsPageState extends State<AdminAppointmentsPage> {
  String filter = 'Needs action';
  String departmentFilter = 'All departments';
  String appointmentTypeFilter = 'All appointments';
  bool showHistory = false;
  final Set<String> selectedIds = <String>{};
  final Set<String> _archivingIds = <String>{};
  bool archiving = false;
  final _search = TextEditingController();
  late Stream<List<AppointmentModel>> _appointmentsStream;

  @override
  void initState() {
    super.initState();
    _appointmentsStream = widget.repository.watchAppointments();
  }

  @override
  void didUpdateWidget(covariant AdminAppointmentsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.repository, oldWidget.repository)) {
      _appointmentsStream = widget.repository.watchAppointments();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Page(
    title: widget.repository.currentAccessRole == AccessRole.portalStaff
        ? 'Appointments'
        : 'PACC Appointments',
    subtitle: widget.repository.currentAccessRole == AccessRole.portalStaff
        ? 'Manage today’s PACC appointments and scheduling.'
        : 'Review, schedule, and manage counseling appointments.',
    child: StreamBuilder<List<AppointmentModel>>(
      stream: _appointmentsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) return const _AccessPanel();
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return Semantics(
            label: 'Loading appointments',
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        final now = DateTime.now();
        final records = snapshot.data ?? const <AppointmentModel>[];
        if (widget.seenController != null &&
            (widget.repository.isSuperAdmin ||
                widget.repository.currentAccessRole == AccessRole.admin ||
                widget.repository.currentAccessRole ==
                    AccessRole.portalStaff)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              widget.seenController?.markAppointmentsSeen(records);
            }
          });
        }
        final counts = appointmentQueueCounts(records, now);
        final all = appointmentRecordsForView(
          records,
          now,
          showHistory: showHistory,
        );
        final selectedQueue = switch (filter) {
          'Needs action' => AppointmentQueue.needsAction,
          'Today' => AppointmentQueue.today,
          'Upcoming' => AppointmentQueue.upcoming,
          'Completed' => AppointmentQueue.completed,
          'Cancelled' => AppointmentQueue.cancelled,
          _ => null,
        };
        final categoryRecords = appointmentRecordsForView(
          records,
          now,
          showHistory: showHistory,
          queue: selectedQueue,
        );
        final departments =
            (showHistory ? all : records)
                .map((a) => a.department ?? '')
                .where((a) => a.isNotEmpty)
                .toSet()
                .toList()
              ..sort();
        final effectiveDepartment =
            departmentFilter == 'All departments' ||
                    departments.contains(departmentFilter)
                ? departmentFilter
                : 'All departments';
        final query = _search.text.trim().toLowerCase();
        final items = categoryRecords.where((a) {
          final isFollowUp = (a.parentAppointmentId ?? '').trim().isNotEmpty;
          final matchesType = switch (appointmentTypeFilter) {
            'Follow-up' => isFollowUp,
            'Initial' => !isFollowUp,
            _ => true,
          };
          return matchesType &&
              (query.isEmpty ||
                  a.fullName.toLowerCase().contains(query) ||
                  a.userId.toLowerCase().contains(query)) &&
              (effectiveDepartment == 'All departments' ||
                  a.department == effectiveDepartment);
        }).toList();
        if (filter == 'Upcoming') {
          items.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
        }
        final needsAction = counts[AppointmentQueue.needsAction] ?? 0;
        final todayCount = counts[AppointmentQueue.today] ?? 0;
        final upcoming = counts[AppointmentQueue.upcoming] ?? 0;
        final completed = counts[AppointmentQueue.completed] ?? 0;
        final cancelled = counts[AppointmentQueue.cancelled] ?? 0;
        final hasActiveFilters =
            query.isNotEmpty ||
            effectiveDepartment != 'All departments' ||
            appointmentTypeFilter != 'All appointments';
        selectedIds.removeWhere(
          (id) => !items.any((appointment) => appointment.id == id),
        );
        final selectable = showHistory
            ? <AppointmentModel>[]
            : items
                  .where(
                    (appointment) =>
                        appointment.isFinalized && !appointment.isArchived,
                  )
                  .toList();
        final allSelected =
            selectable.isNotEmpty &&
            selectable.every(
              (appointment) => selectedIds.contains(appointment.id),
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppointmentApprovalsPanel(
              repository: widget.repository,
              appointments: records,
              onOpen: (appointment) => _AppointmentCard(
                item: appointment,
                repository: widget.repository,
                selected: false,
                archiving: false,
                onSelected: null,
                onArchive: null,
                now: DateTime.now(),
                seenController: widget.seenController,
                confirmedSlotConflict: confirmedSlotConflictFor(
                  appointment,
                  records,
                ),
              )._showReviewDialog(context),
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  icon: Icon(Icons.inbox_outlined),
                  label: Text('Active queue'),
                ),
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.history_outlined),
                  label: Text('History'),
                ),
              ],
              selected: {showHistory},
              onSelectionChanged: (value) => setState(() {
                showHistory = value.first;
                filter = showHistory ? 'All' : 'Needs action';
                departmentFilter = 'All departments';
                appointmentTypeFilter = 'All appointments';
                selectedIds.clear();
              }),
            ),
            const SizedBox(height: 16),
            if (!showHistory)
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 1200
                      ? 6
                      : constraints.maxWidth >= 720
                      ? 3
                      : constraints.maxWidth >= 460
                      ? 2
                      : 1;
                  final width =
                      (constraints.maxWidth - (columns - 1) * 12) / columns;
                  final cards = <Widget>[
                    SizedBox(
                      width: width,
                      child: _AppointmentSummaryCard(
                        label: 'All active',
                        value: all.length,
                        subtitle: 'All non-archived records',
                        icon: Icons.inbox_outlined,
                        selected: filter == 'All',
                        accentColor: AdminColors.ink,
                        accentBg: AdminColors.surfaceMuted,
                        onTap: () => setState(() => filter = 'All'),
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _AppointmentSummaryCard(
                        label: 'Needs action',
                        value: needsAction,
                        subtitle: 'Awaiting review',
                        icon: Icons.priority_high_rounded,
                        selected: filter == 'Needs action',
                        accentColor: AdminColors.amberFg,
                        accentBg: AdminColors.amberBg,
                        onTap: () => setState(() => filter = 'Needs action'),
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _AppointmentSummaryCard(
                        label: 'Today',
                        value: todayCount,
                        subtitle: 'Scheduled for today',
                        icon: Icons.today_outlined,
                        selected: filter == 'Today',
                        accentColor: AdminColors.blueFg,
                        accentBg: AdminColors.blueBg,
                        onTap: () => setState(() => filter = 'Today'),
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _AppointmentSummaryCard(
                        label: 'Upcoming',
                        value: upcoming,
                        subtitle: 'Confirmed future dates',
                        icon: Icons.event_available_outlined,
                        selected: filter == 'Upcoming',
                        accentColor: AdminColors.violetFg,
                        accentBg: AdminColors.violetBg,
                        onTap: () => setState(() => filter = 'Upcoming'),
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _AppointmentSummaryCard(
                        label: 'Completed',
                        value: completed,
                        subtitle: 'Finished, including archived',
                        icon: Icons.task_alt_outlined,
                        selected: filter == 'Completed',
                        accentColor: AdminColors.greenFg,
                        accentBg: AdminColors.greenBg,
                        onTap: () => setState(() => filter = 'Completed'),
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _AppointmentSummaryCard(
                        label: 'Cancelled',
                        value: cancelled,
                        subtitle: 'Cancelled appointments',
                        icon: Icons.cancel_outlined,
                        selected: filter == 'Cancelled',
                        accentColor: AdminColors.redFg,
                        accentBg: AdminColors.redBg,
                        onTap: () => setState(() => filter = 'Cancelled'),
                      ),
                    ),
                  ];
                  return Wrap(spacing: 12, runSpacing: 12, children: cards);
                },
              ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: _box,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 300),
                        child: TextField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: AdminColors.ink,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            filled: true,
                            fillColor: AdminColors.canvas,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            prefixIcon: const Icon(
                              Icons.search,
                              size: 18,
                              color: AdminColors.muted,
                            ),
                            suffixIcon: _search.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear search',
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                    ),
                                    onPressed: () {
                                      _search.clear();
                                      setState(() {});
                                    },
                                  ),
                            hintText: 'Search student name',
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: AdminColors.border,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: AdminColors.accentStrong,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      for (final dropdown in [
                        (
                          key: ValueKey(
                            '$showHistory-$filter-$effectiveDepartment',
                          ),
                          maxWidth: 290.0,
                          label: 'Department',
                          icon: Icons.apartment_outlined,
                          value: effectiveDepartment,
                          defaultValue: 'All departments',
                          options: ['All departments', ...departments],
                          onChanged: (String? v) => setState(
                            () => departmentFilter = v ?? 'All departments',
                          ),
                        ),
                        (
                          key: ValueKey('type-$appointmentTypeFilter'),
                          maxWidth: 220.0,
                          label: 'Appointment type',
                          icon: Icons.event_note_outlined,
                          value: appointmentTypeFilter,
                          defaultValue: 'All appointments',
                          options: const [
                            'All appointments',
                            'Initial',
                            'Follow-up',
                          ],
                          onChanged: (String? v) => setState(
                            () =>
                                appointmentTypeFilter = v ?? 'All appointments',
                          ),
                        ),
                      ])
                        () {
                          final isFiltered =
                              dropdown.value != dropdown.defaultValue;
                          return ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: dropdown.maxWidth,
                            ),
                            child: DropdownButtonFormField<String>(
                              key: dropdown.key,
                              isExpanded: true,
                              initialValue: dropdown.value,
                              icon: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 20,
                                color: isFiltered
                                    ? AdminColors.ink
                                    : AdminColors.muted,
                              ),
                              dropdownColor: AdminColors.surface,
                              borderRadius: BorderRadius.circular(12),
                              elevation: 4,
                              menuMaxHeight: 320,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AdminColors.ink,
                              ),
                              selectedItemBuilder: (context) => [
                                for (final option in dropdown.options)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Tooltip(
                                      message: option,
                                      child: Text(
                                        option,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                              ],
                              decoration: InputDecoration(
                                isDense: true,
                                filled: true,
                                fillColor: isFiltered
                                    ? AdminColors.accentSoft.withValues(
                                        alpha: 0.45,
                                      )
                                    : AdminColors.canvas,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 12,
                                ),
                                labelText: dropdown.label,
                                labelStyle: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: isFiltered
                                      ? AdminColors.ink
                                      : AdminColors.muted,
                                ),
                                prefixIcon: Icon(
                                  dropdown.icon,
                                  size: 18,
                                  color: isFiltered
                                      ? AdminColors.accentStrong
                                      : AdminColors.muted,
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(
                                    color: isFiltered
                                        ? AdminColors.accentStrong
                                        : AdminColors.border,
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: const BorderSide(
                                    color: AdminColors.accentStrong,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                              items: [
                                for (final option in dropdown.options)
                                  DropdownMenuItem(
                                    value: option,
                                    child: Text(
                                      option,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: dropdown.onChanged,
                            ),
                          );
                        }(),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Showing ${items.length} of ${categoryRecords.length} ${showHistory ? 'archived ' : ''}appointments${!showHistory && (selectedQueue == AppointmentQueue.completed || selectedQueue == AppointmentQueue.cancelled) ? ' · includes archived records' : ''}',
                    style: const TextStyle(
                      color: AdminColors.muted,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (!showHistory &&
                !widget.repository.isSuperAdmin &&
                widget.repository.currentAccessRole != AccessRole.admin &&
                widget.repository.currentAccessRole != AccessRole.portalStaff &&
                selectable.isNotEmpty)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            value: allSelected,
                            tristate: selectedIds.isNotEmpty && !allSelected,
                            onChanged: archiving
                                ? null
                                : (value) => setState(() {
                                    if (allSelected || value == false) {
                                      selectedIds.clear();
                                    } else {
                                      selectedIds.addAll(
                                        selectable.map(
                                          (appointment) => appointment.id,
                                        ),
                                      );
                                    }
                                  }),
                          ),
                          Text('Select finished (${selectable.length})'),
                        ],
                      ),
                      if (selectedIds.isNotEmpty)
                        FilledButton.icon(
                          onPressed: archiving ? null : _bulkArchive,
                          icon: archiving
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.archive_outlined),
                          label: Text(
                            archiving
                                ? 'Moving ${selectedIds.length} appointments…'
                                : 'Move to history (${selectedIds.length})',
                          ),
                        ),
                      if (selectedIds.isNotEmpty)
                        TextButton(
                          onPressed: archiving
                              ? null
                              : () => setState(() => selectedIds.clear()),
                          child: const Text('Clear selection'),
                        ),
                    ],
                  ),
                ),
              ),
            if (items.isEmpty)
              _AppointmentEmptyState(
                showHistory: showHistory,
                filter: filter,
                hasActiveFilters: hasActiveFilters,
                onClearFilters: hasActiveFilters
                    ? () {
                        _search.clear();
                        setState(() {
                          departmentFilter = 'All departments';
                          appointmentTypeFilter = 'All appointments';
                        });
                      }
                    : null,
              )
            else ...[
              if (MediaQuery.sizeOf(context).width >= 760)
                _AppointmentListHeader(
                  hasCheckboxColumn:
                      !showHistory &&
                      !widget.repository.isSuperAdmin &&
                      widget.repository.currentAccessRole != AccessRole.admin &&
                      widget.repository.currentAccessRole !=
                          AccessRole.portalStaff &&
                      selectable.isNotEmpty,
                ),
              for (var index = 0; index < items.length; index++) ...[
                if (filter == 'Upcoming' &&
                    (index == 0 ||
                        !_sameDay(
                          items[index - 1].scheduledAt,
                          items[index].scheduledAt,
                        )))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      _date(items[index].scheduledAt),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AdminColors.ink,
                      ),
                    ),
                  ),
                _AppointmentCard(
                  item: items[index],
                  repository: widget.repository,
                  now: now,
                  selected: selectedIds.contains(items[index].id),
                  archiving: _archivingIds.contains(items[index].id),
                  seenController: widget.seenController,
                  confirmedSlotConflict: confirmedSlotConflictFor(
                    items[index],
                    records,
                  ),
                  onSelected:
                      !showHistory &&
                          items[index].isFinalized &&
                          !items[index].isArchived
                      ? (archiving
                            ? null
                            : (value) => setState(() {
                                if (value) {
                                  selectedIds.add(items[index].id);
                                } else {
                                  selectedIds.remove(items[index].id);
                                }
                              }))
                      : null,
                  onArchive: !showHistory && !items[index].isArchived
                      ? (_archivingIds.contains(items[index].id) || archiving
                            ? null
                            : () => _archiveOne(items[index]))
                      : null,
                ),
              ],
            ],
          ],
        );
      },
    ),
  );

  Future<void> _archiveOne(AppointmentModel appointment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Move to history appointment?'),
        content: const Text(
          'This finished appointment will be kept safely in History.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Move to history'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (_archivingIds.contains(appointment.id)) return;
    setState(() => _archivingIds.add(appointment.id));
    try {
      await widget.repository.archiveAppointments(
        appointmentIds: [appointment.id],
        archived: true,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Appointment moved to History.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'The appointment could not be updated. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _archivingIds.remove(appointment.id));
    }
  }

  Future<void> _bulkArchive() async {
    if (archiving || selectedIds.isEmpty) return;
    final ids = selectedIds.toList();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Move to History ${ids.length} appointments?'),
        content: const Text(
          'Only finished appointments are included. They will remain available in History.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Move to History'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || archiving) return;
    setState(() => archiving = true);
    try {
      final count = await widget.repository.archiveAppointments(
        appointmentIds: ids,
        archived: true,
      );
      if (mounted) {
        setState(() => selectedIds.clear());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$count appointments moved to History.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'The selected appointments could not be updated. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => archiving = false);
    }
  }
}

class PortalAccessStatusScreen extends StatefulWidget {
  const PortalAccessStatusScreen({
    super.key,
    required this.repository,
    required this.evaluation,
  });

  final AdminPortalRepository repository;
  final PortalAccessEvaluation evaluation;

  @override
  State<PortalAccessStatusScreen> createState() =>
      _PortalAccessStatusScreenState();
}

class _PortalAccessStatusScreenState extends State<PortalAccessStatusScreen> {
  bool _busy = false;
  String? _message;

  String get _roleLabel =>
      widget.evaluation.requestedRole == AccessRole.counselor
      ? 'Counselor'
      : 'PACC Staff';

  ({IconData icon, String title, String body}) get _content => switch (widget
      .evaluation
      .state) {
    PortalAccessState.emailVerificationRequired => (
      icon: Icons.mark_email_unread_outlined,
      title: 'Email Verification Required',
      body:
          'Your password is correct, but your email address must be verified before your PACC access request can be reviewed.',
    ),
    PortalAccessState.pendingAdminApproval => (
      icon: Icons.hourglass_top_rounded,
      title: 'Access Request Pending',
      body:
          'Your email has been verified. Your PACC portal access request is waiting for administrator approval.',
    ),
    PortalAccessState.moreInformationRequired => (
      icon: Icons.info_outline_rounded,
      title: 'More Information Required',
      body: widget.evaluation.reason?.trim().isNotEmpty == true
          ? widget.evaluation.reason!
          : 'An administrator needs more information before this access request can be approved.',
    ),
    PortalAccessState.suspended => (
      icon: Icons.pause_circle_outline_rounded,
      title: 'Account Access Suspended',
      body:
          'Your PACC portal access is currently suspended. Contact an authorized MindMate administrator if you believe this is an error.',
    ),
    PortalAccessState.rejected => (
      icon: Icons.cancel_outlined,
      title: 'Access Request Closed',
      body:
          'This PACC portal access request was not approved. Contact an authorized MindMate administrator for assistance.',
    ),
    PortalAccessState.disabled => (
      icon: Icons.block_outlined,
      title: 'Account Access Disabled',
      body:
          'This account is not currently enabled for PACC portal access. Contact an authorized MindMate administrator.',
    ),
    PortalAccessState.accountNotFound => (
      icon: Icons.person_search_outlined,
      title: 'Portal Account Not Found',
      body:
          'This account does not have a PACC portal access request. Request access or contact an authorized administrator.',
    ),
    PortalAccessState.noPortalRole => (
      icon: Icons.lock_outline_rounded,
      title: 'Portal Access Not Available',
      body:
          'This account does not currently have an approved PACC portal role.',
    ),
    PortalAccessState.granted => (
      icon: Icons.verified_outlined,
      title: 'Access Approved',
      body: 'Your PACC portal account is active.',
    ),
  };

  Future<void> _continue() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final latest = await widget.repository.evaluatePortalAccess(
        refreshUser: true,
      );
      if (!mounted) return;
      if (latest.isGranted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => AdminPortalHome(repository: widget.repository),
          ),
        );
        return;
      }
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => PortalAccessStatusScreen(
            repository: widget.repository,
            evaluation: latest,
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = FirebaseErrorMessage.describe(
            error,
            fallback:
                'We could not refresh your access status. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final cooldown = await widget.repository.resendStaffVerificationEmail();
      if (!mounted) return;
      setState(() {
        _message = cooldown == Duration.zero
            ? 'A new verification email was sent to ${widget.evaluation.email}.'
            : 'Please wait ${cooldown.inSeconds} seconds before requesting another email.';
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = FirebaseErrorMessage.describe(
            error,
            fallback:
                'We could not send a verification email. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.repository.signOut();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        _adminAuthRoute(
          context,
          AdminLoginScreen(repository: widget.repository),
        ),
        (_) => false,
      );
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = FirebaseErrorMessage.describe(
            error,
            fallback: 'Could not sign out right now. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = _content;
    final verificationRequired =
        widget.evaluation.state == PortalAccessState.emailVerificationRequired;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(content.icon, size: 52, color: _yellow),
                      const SizedBox(height: 18),
                      Text(
                        content.title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        content.body,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AdminColors.muted,
                          height: 1.45,
                        ),
                      ),
                      if (visibleContactEmail(widget.evaluation.email).isNotEmpty) ...[
                        const SizedBox(height: 18),
                        _AccessDetail(
                          label: 'Email',
                          value: visibleContactEmail(widget.evaluation.email),
                        ),
                      ],
                      if (widget.evaluation.requestedRole != null) ...[
                        const SizedBox(height: 10),
                        _AccessDetail(
                          label: 'Requested role',
                          value: _roleLabel,
                        ),
                      ],
                      if (widget.evaluation.reference != null) ...[
                        const SizedBox(height: 10),
                        _AccessDetail(
                          label: 'Reference',
                          value: widget.evaluation.reference!,
                        ),
                      ],
                      if (verificationRequired ||
                          widget.evaluation.state ==
                              PortalAccessState.pendingAdminApproval) ...[
                        const SizedBox(height: 22),
                        _AccessProgress(verified: !verificationRequired),
                      ],
                      if (_message != null) ...[
                        const SizedBox(height: 18),
                        Text(
                          _message!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AdminColors.muted),
                        ),
                      ],
                      const SizedBox(height: 26),
                      if (verificationRequired)
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _busy ? null : _resend,
                            child: Text(
                              _busy ? 'Sending…' : 'Resend Verification Email',
                            ),
                          ),
                        ),
                      if (verificationRequired) const SizedBox(height: 10),
                      if (verificationRequired ||
                          widget.evaluation.state ==
                              PortalAccessState.pendingAdminApproval)
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: _busy ? null : _continue,
                            child: Text(_busy ? 'Checking…' : 'Continue'),
                          ),
                        ),
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: _busy ? null : _signOut,
                        child: const Text('Sign Out'),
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

class _AccessDetail extends StatelessWidget {
  const _AccessDetail({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(label, style: const TextStyle(color: AdminColors.muted)),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    ],
  );
}

class _AccessProgress extends StatelessWidget {
  const _AccessProgress({required this.verified});
  final bool verified;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AdminColors.surfaceMuted,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      children: [
        _step(Icons.check_rounded, 'Access request', true),
        _step(
          verified ? Icons.check_rounded : Icons.mail_outline_rounded,
          'Email verification',
          verified,
        ),
        _step(Icons.hourglass_top_rounded, 'Administrator approval', false),
      ],
    ),
  );

  Widget _step(IconData icon, String label, bool complete) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Icon(
          icon,
          size: 17,
          color: complete ? AdminColors.success : AdminColors.muted,
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontWeight: complete ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        const Spacer(),
        Text(
          complete ? 'Complete' : 'Pending',
          style: const TextStyle(fontSize: 12, color: AdminColors.muted),
        ),
      ],
    ),
  );
}

class _AppointmentSummaryCard extends StatelessWidget {
  const _AppointmentSummaryCard({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.selected = false,
    this.accentColor = AdminColors.accentStrong,
    this.accentBg = AdminColors.accentFaint,
  });
  final String label;
  final int value;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;
  final Color accentColor;
  final Color accentBg;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: '$label: $value. $subtitle',
    child: Material(
      color: selected ? accentBg.withValues(alpha: 0.45) : AdminColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? accentColor : AdminColors.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accentBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: accentColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AdminColors.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$value',
                      style: const TextStyle(
                        fontSize: 26,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        color: AdminColors.ink,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AdminColors.muted,
                        fontSize: 12,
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
  );
}

class _AppointmentEmptyState extends StatelessWidget {
  const _AppointmentEmptyState({
    required this.showHistory,
    required this.filter,
    required this.hasActiveFilters,
    this.onClearFilters,
  });

  final bool showHistory;
  final String filter;
  final bool hasActiveFilters;
  final VoidCallback? onClearFilters;

  @override
  Widget build(BuildContext context) {
    final title = hasActiveFilters
        ? 'No matching appointments'
        : showHistory
        ? 'No archived appointments'
        : filter == 'Cancelled'
        ? 'No cancelled appointments'
        : filter == 'Completed'
        ? 'No completed appointments'
        : 'No appointments in $filter';
    final message = hasActiveFilters
        ? 'Try clearing or adjusting your search, department, or appointment type filters.'
        : showHistory
        ? 'Archived counseling appointments will appear here for reference.'
        : 'Appointments matching this category will appear here automatically.';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      decoration: _box,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            hasActiveFilters
                ? Icons.filter_list_off_outlined
                : filter == 'Cancelled'
                ? Icons.cancel_outlined
                : Icons.event_note_outlined,
            size: 36,
            color: AdminColors.muted,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AdminColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AdminColors.muted,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
          if (onClearFilters != null) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onClearFilters,
              icon: const Icon(Icons.clear, size: 16),
              label: const Text('Clear filters'),
            ),
          ],
        ],
      ),
    );
  }
}

class _AppointmentCard extends StatelessWidget {
  const _AppointmentCard({
    required this.item,
    required this.repository,
    required this.selected,
    required this.archiving,
    required this.onSelected,
    required this.onArchive,
    required this.now,
    this.seenController,
    this.confirmedSlotConflict,
  });
  final AppointmentModel item;
  final AdminPortalRepository repository;
  final bool selected;
  final bool archiving;
  final ValueChanged<bool>? onSelected;
  final VoidCallback? onArchive;
  final DateTime now;
  final PortalBadgeSeenController? seenController;
  final AppointmentModel? confirmedSlotConflict;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: selected ? AdminColors.accentFaint : AdminColors.surface,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(
        color: selected ? AdminColors.accentStrong : AdminColors.border,
        width: selected ? 1.5 : 1,
      ),
    ),
    child: LayoutBuilder(
      builder: (context, box) {
        final student = Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.fullName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AdminColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              if (item.userId.trim().isNotEmpty &&
                  repository.currentAccessRole.canAccessClinicalData)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ViewStudentInformationButton(
                        userId: item.userId,
                        canView:
                            repository.currentAccessRole.canAccessClinicalData,
                      ),
                      if (canOpenStudentCaseHistory(repository))
                        StudentCaseHistoryButton(
                          repository: repository,
                          studentId: item.userId,
                          studentName: item.fullName,
                        ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        key: Key('appointment-requirements-${item.id}'),
                        onPressed: () => showStudentRequirementsDialog(
                          context,
                          userId: item.userId,
                          studentName: item.fullName,
                        ),
                        icon: const Icon(Icons.checklist_outlined, size: 17),
                        label: const Text('Review Requirements'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
        final schedule = Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _date(item.scheduledAt),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AdminColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.scheduledTime.isEmpty
                    ? 'Awaiting scheduling'
                    : item.scheduledTime,
                style: const TextStyle(
                  fontSize: 12,
                  color: AdminColors.muted,
                ),
              ),
            ],
          ),
        );
        final department = Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.department ?? 'Department not provided',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AdminColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.course ?? 'Course not provided',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: AdminColors.muted,
                ),
              ),
            ],
          ),
        );
        final isAdminRole =
            repository.isSuperAdmin ||
            repository.currentAccessRole == AccessRole.admin;
        final isReadOnlyRole =
            isAdminRole ||
            repository.currentAccessRole == AccessRole.portalStaff;
        final canReview = !isReadOnlyRole && canReviewAppointment(item, now);
        final isFollowUp = (item.parentAppointmentId ?? '').trim().isNotEmpty;
        final statusBadges = Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (isFollowUp)
              AdminStatusBadge.fromStatus(
                domain: AdminStatusDomain.appointmentType,
                status: 'follow_up',
                compact: true,
              ),
            AdminStatusBadge.fromStatus(
              domain: AdminStatusDomain.appointment,
              status: item.status,
              labelOverride: _formalLabel(item.status),
              compact: true,
            ),
          ],
        );
        final action = OutlinedButton.icon(
          onPressed: () => _showReviewDialog(context),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
          icon: Icon(
            isAdminRole || canReview
                ? Icons.rate_review_outlined
                : Icons.visibility_outlined,
            size: 16,
          ),
          label: Text(isAdminRole || canReview ? 'Review' : 'View'),
        );
        final historyAction =
            !isReadOnlyRole &&
                item.isFinalized &&
                !item.isArchived &&
                onArchive != null
            ? IconButton(
                tooltip: 'Move to history',
                onPressed: archiving ? null : onArchive,
                icon: archiving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.archive_outlined, size: 19),
              )
            : const SizedBox.shrink();
        if (box.maxWidth < 700) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (onSelected != null && !isReadOnlyRole)
                    Checkbox(
                      value: selected,
                      onChanged: (value) => onSelected!(value ?? false),
                    ),
                  student,
                  const SizedBox(width: 4),
                  historyAction,
                  action,
                ],
              ),
              const SizedBox(height: 10),
              Row(children: [schedule, department]),
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: statusBadges),
            ],
          );
        }
        return Row(
          children: [
            if (onSelected != null && !isReadOnlyRole)
              Checkbox(
                value: selected,
                onChanged: (value) => onSelected!(value ?? false),
              ),
            student,
            const SizedBox(width: 16),
            schedule,
            const SizedBox(width: 16),
            department,
            const SizedBox(width: 12),
            statusBadges,
            const SizedBox(width: 8),
            historyAction,
            action,
          ],
        );
      },
    ),
  );

  Future<void> _showReviewDialog(BuildContext context) async {
    final currentStatus = item.lifecycleStatus;
    final isAdminRole =
        repository.isSuperAdmin ||
        repository.currentAccessRole == AccessRole.admin;
    final isReadOnlyRole =
        isAdminRole || repository.currentAccessRole == AccessRole.portalStaff;
    if (isReadOnlyRole) {
      seenController?.markAppointmentsSeen([item]);
    }
    final canReview =
        !isReadOnlyRole && canReviewAppointment(item, DateTime.now());
    final canUploadClinicalAttachments =
        repository.currentAccessRole == AccessRole.counselor &&
        !repository.isSuperAdmin;
    final future = item.scheduledAt.isAfter(DateTime.now());
    final pendingStudent =
        item.hasPendingScheduleChange && item.proposedBy == 'student';
    final hasConfirmedSlotConflict =
        confirmedSlotConflict != null &&
        currentStatus != AppointmentStatus.confirmed;
    final agreementRequestId =
        'staff_accept_${DateTime.now().microsecondsSinceEpoch}';
    var action = pendingStudent
        ? 'accept'
        : item.hasPendingScheduleChange
        ? 'rescheduled'
        : currentStatus == AppointmentStatus.confirmed && future
        ? 'rescheduled'
        : currentStatus == AppointmentStatus.confirmed
        ? 'completed'
        : currentStatus == AppointmentStatus.rescheduleProposed ||
              hasConfirmedSlotConflict
        ? 'rescheduled'
        : 'confirmed';
    String reason = _appointmentReasons(action).first;
    final customReason = TextEditingController();
    final sessionSummary = TextEditingController();
    final selectedClinicalFiles = <PendingSessionEvidenceFile>[];
    List<SessionEvidenceAttachment>? uploadedClinicalFiles;
    // Required by the server when the super-admin acts on an appointment that
    // a college counselor is assigned to (college-scoped approval).
    final exceptionReason = TextEditingController();
    String? exceptionReasonValue() {
      final text = exceptionReason.text.trim();
      return repository.isSuperAdmin && text.isNotEmpty ? text : null;
    }

    DateTime? proposedDate;
    List<AppointmentSlot> proposedSlots = const [];
    AppointmentSlot? proposedSlot;
    var loadingProposedSlots = false;
    var submitting = false;
    String? proposedSlotsMessage;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _DialogControllerScope(
        controllers: [
          customReason,
          sessionSummary,
          exceptionReason,
        ],
        child: StatefulBuilder(
          builder: (dialogContext, setDialogState) => PopScope(
            canPop: !submitting,
            child: AlertDialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 24,
            ),
            titlePadding: const EdgeInsets.fromLTRB(28, 26, 28, 0),
            contentPadding: const EdgeInsets.fromLTRB(28, 20, 28, 8),
            actionsPadding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  canReview ? 'Review appointment' : 'Appointment details',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 5),
                Text(
                  item.fullName,
                  style: const TextStyle(
                    color: AdminColors.muted,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 660,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (item.hasPendingScheduleChange) ...[
                      Text(
                        item.hasVerifiedPendingScheduleChange
                            ? 'Current reserved time'
                            : 'Current recorded time',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text('${item.scheduledAt} - ${item.scheduledTime}'),
                      const SizedBox(height: 8),
                      Text(
                        'Proposed time: ${item.proposedScheduledAt} - ${item.proposedScheduledTime ?? ''}',
                      ),
                      Text(
                        !item.hasVerifiedPendingScheduleChange
                            ? 'Older proposal: verify its current reservation before proposing another time.'
                            : pendingStudent
                            ? 'Student is awaiting your agreement. The current time remains reserved.'
                            : 'Awaiting student agreement. The current time remains reserved.',
                      ),
                      const Divider(height: 28),
                    ],
                    const _AppointmentSectionHeader(
                      icon: Icons.person_outline,
                      title: 'Client information',
                    ),
                    const SizedBox(height: 12),
                    _AppointmentFieldGrid(
                      fields: [
                        _AppointmentFieldData(
                          isSyntheticStudentEmail(item.email)
                              ? 'Student number'
                              : 'Email address',
                          formatStudentIdentifier(email: item.email),
                        ),
                        _AppointmentFieldData(
                          'Contact number',
                          item.contactNumber,
                        ),
                        _AppointmentFieldData(
                          'Course and year',
                          '${item.course ?? 'Not provided'} • ${item.yearLevel ?? 'Not provided'}',
                        ),
                        _AppointmentFieldData(
                          'Preferred contact',
                          item.preferredContactMethod,
                        ),
                        _AppointmentFieldData(
                          'Previous counseling',
                          item.therapyBefore ?? 'Not provided',
                        ),
                      ],
                    ),
                    const Divider(height: 34),
                    const _AppointmentSectionHeader(
                      icon: Icons.event_note_outlined,
                      title: 'Request details',
                    ),
                    const SizedBox(height: 12),
                    _AppointmentField(
                      label: 'Primary concern',
                      value: item.concern,
                      prominent: true,
                    ),
                    const SizedBox(height: 12),
                    _AppointmentFieldGrid(
                      fields: [
                        _AppointmentFieldData(
                          'Requested schedule',
                          '${_date(item.scheduledAt)} • ${item.scheduledTime}',
                        ),
                        _AppointmentFieldData(
                          'Current status',
                          _formalLabel(item.status),
                        ),
                        if ((item.staffReply ?? '').isNotEmpty)
                          _AppointmentFieldData(
                            'Decision reason',
                            item.staffReply!,
                          ),
                        if (item.proposedScheduledAt != null)
                          _AppointmentFieldData(
                            'Legacy schedule update',
                            '${_date(item.proposedScheduledAt)} • ${item.proposedScheduledTime ?? ''}',
                          ),
                      ],
                    ),
                    if (!canReview) ...[
                      const SizedBox(height: 22),
                      _AppointmentNotice(
                        icon: Icons.lock_outline,
                        message: item.isArchived
                            ? 'This appointment is archived. Details are read-only.'
                            : isAdminRole
                            ? 'Admin review is read-only. Only assigned counselors can update appointment decisions.'
                            : isReadOnlyRole
                            ? 'Appointment decisions are read-only for your role.'
                            : currentStatus == AppointmentStatus.confirmed
                            ? 'This appointment is scheduled for a future date. Outcome actions become available on its scheduled day.'
                            : 'This appointment has been finalized. The recorded decision is read-only.',
                      ),
                      if (currentStatus == AppointmentStatus.completed)
                        ClinicalInterviewRecordViewer(
                          repository: repository,
                          appointmentId: item.id,
                        ),
                    ] else ...[
                      const Divider(height: 34),
                      const _AppointmentSectionHeader(
                        icon: Icons.fact_check_outlined,
                        title: 'PACC decision',
                      ),
                      const SizedBox(height: 14),
                      if (hasConfirmedSlotConflict) ...[
                        _AppointmentNotice(
                          icon: Icons.event_busy_outlined,
                          message:
                              'This time slot is already confirmed for another student (${confirmedSlotConflict!.fullName}). Re-schedule this appointment to another available time.',
                        ),
                        const SizedBox(height: 12),
                      ],
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: action,
                        decoration: const InputDecoration(labelText: 'Action'),
                        items: [
                          if (pendingStudent)
                            const DropdownMenuItem(
                              value: 'accept',
                              child: Text(
                                'Accept student proposed time',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          if (!item.hasPendingScheduleChange &&
                              !hasConfirmedSlotConflict &&
                              currentStatus != AppointmentStatus.confirmed &&
                              currentStatus !=
                                  AppointmentStatus.rescheduleProposed)
                            const DropdownMenuItem(
                              value: 'confirmed',
                              child: Text(
                                'Confirm appointment',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          const DropdownMenuItem(
                            value: 'rescheduled',
                            child: Text(
                              'Re-schedule appointment',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (currentStatus == AppointmentStatus.confirmed &&
                              !future) ...[
                            const DropdownMenuItem(
                              value: 'completed',
                              child: Text(
                                'Mark session as completed',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const DropdownMenuItem(
                              value: 'no_show',
                              child: Text(
                                'Mark as Did Not Attend',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ],
                        onChanged: submitting
                            ? null
                            : (value) => setDialogState(() {
                                action = value!;
                                reason = _appointmentReasons(action).first;
                              }),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        key: ValueKey('reason-$action'),
                        initialValue: reason,
                        decoration: const InputDecoration(
                          labelText: 'Decision reason',
                        ),
                        items: _appointmentReasons(action)
                            .map(
                              (value) => DropdownMenuItem(
                                value: value,
                                child: Text(
                                  value,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: submitting
                            ? null
                            : (value) => setDialogState(() => reason = value!),
                      ),
                      if (repository.isSuperAdmin) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: exceptionReason,
                          enabled: !submitting,
                          maxLength: 500,
                          decoration: const InputDecoration(
                            labelText: 'Administrator exception reason',
                            helperText:
                                'Required when a counselor is assigned to this '
                                "student's college.",
                          ),
                        ),
                      ],
                      if (action == 'rescheduled') ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: customReason,
                          maxLength: 500,
                          decoration: InputDecoration(
                            labelText: reason == 'Other'
                                ? 'Custom reschedule reason (required)'
                                : 'Additional reschedule context (optional)',
                          ),
                        ),
                      ],
                      if (action == 'rescheduled') ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () async {
                                final picked = await showDatePicker(
                                  context: dialogContext,
                                  initialDate: DateTime.now().add(
                                    const Duration(days: 1),
                                  ),
                                  firstDate: DateTime.now(),
                                  lastDate: DateTime.now().add(
                                    const Duration(days: 365),
                                  ),
                                );
                                if (picked != null) {
                                  setDialogState(() {
                                    proposedDate = picked;
                                    proposedSlot = null;
                                    proposedSlots = const [];
                                    proposedSlotsMessage = null;
                                    loadingProposedSlots = true;
                                  });
                                  try {
                                    final slots = await repository
                                        .getAvailableAppointmentSlots(picked);
                                    if (dialogContext.mounted) {
                                      setDialogState(() {
                                        proposedSlots = slots;
                                        loadingProposedSlots = false;
                                        proposedSlotsMessage = slots.isEmpty
                                            ? 'No available appointment times for this date.'
                                            : null;
                                      });
                                    }
                                  } catch (_) {
                                    if (dialogContext.mounted) {
                                      setDialogState(() {
                                        loadingProposedSlots = false;
                                        proposedSlotsMessage =
                                            'Unable to load available appointment times.';
                                      });
                                    }
                                  }
                                }
                              },
                              icon: const Icon(Icons.calendar_today_outlined),
                              label: Text(
                                proposedDate == null
                                    ? 'Select a date'
                                    : _date(proposedDate),
                              ),
                            ),
                            SizedBox(
                              width: 260,
                              child: DropdownButtonFormField<AppointmentSlot>(
                                initialValue: proposedSlot,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Available times',
                                ),
                                hint: Text(
                                  proposedDate == null
                                      ? 'Select a date first'
                                      : loadingProposedSlots
                                      ? 'Loading available times...'
                                      : 'Select an available time',
                                  overflow: TextOverflow.ellipsis,
                                ),
                                items: proposedSlots
                                    .map(
                                      (slot) => DropdownMenuItem(
                                        value: slot,
                                        child: Text(slot.label),
                                      ),
                                    )
                                    .toList(),
                                onChanged:
                                    loadingProposedSlots ||
                                        proposedSlots.isEmpty
                                    ? null
                                    : (slot) => setDialogState(
                                        () => proposedSlot = slot,
                                      ),
                              ),
                            ),
                          ],
                        ),
                        if (proposedSlotsMessage != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            proposedSlotsMessage!,
                            style: const TextStyle(
                              color: AdminColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                      if (action == 'completed') ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: sessionSummary,
                          minLines: 3,
                          maxLines: 8,
                          maxLength: 2000,
                          enabled: !submitting,
                          decoration: const InputDecoration(
                            labelText: 'Session summary (internal)',
                            helperText:
                                'Visible only to authorized clinical staff.',
                          ),
                        ),
                        if (canUploadClinicalAttachments)
                          ClinicalInterviewEditor(
                            files: selectedClinicalFiles,
                            busy: submitting,
                            onRemoveFile: (index) => setDialogState(() {
                              selectedClinicalFiles.removeAt(index);
                              uploadedClinicalFiles = null;
                            }),
                            onChooseFiles: () async {
                              try {
                                final chosen = await openFiles(
                                  acceptedTypeGroups: [
                                    const XTypeGroup(
                                      label: 'Interview materials',
                                      extensions: [
                                        'jpg',
                                        'jpeg',
                                        'png',
                                        'pdf',
                                        'doc',
                                        'docx',
                                      ],
                                    ),
                                  ],
                                );
                                if (!dialogContext.mounted || chosen.isEmpty) {
                                  return;
                                }
                                if (selectedClinicalFiles.length +
                                        chosen.length >
                                    maxSessionEvidenceFiles) {
                                  throw const FormatException(
                                    'Choose no more than five files.',
                                  );
                                }
                                final incoming = <PendingSessionEvidenceFile>[];
                                for (final file in chosen) {
                                  final name = file.name;
                                  final type = sessionEvidenceMimeType(name);
                                  final length = await file.length();
                                  if (!validSessionEvidenceFileName(name) ||
                                      type == null ||
                                      length == 0 ||
                                      length > maxSessionEvidenceFileBytes) {
                                    throw const FormatException(
                                      'Only PNG, JPG, PDF, DOC or DOCX files up to 5 MB are allowed.',
                                    );
                                  }
                                  final bytes = await file.readAsBytes();
                                  if (bytes.length != length) {
                                    throw const FormatException(
                                      'File size changed during selection.',
                                    );
                                  }
                                  incoming.add(
                                    PendingSessionEvidenceFile(
                                      name: name,
                                      contentType: type,
                                      bytes: bytes,
                                    ),
                                  );
                                }
                                if (dialogContext.mounted) {
                                  setDialogState(() {
                                    selectedClinicalFiles.addAll(incoming);
                                    uploadedClinicalFiles = null;
                                  });
                                }
                              } catch (_) {
                                if (dialogContext.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Unable to add files. Use PNG, JPG, PDF, DOC or DOCX up to 5 MB each (max five).',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                          )
                        else
                          const Padding(
                            padding: EdgeInsets.only(top: 12, bottom: 4),
                            child: Text(
                              'Session attachments can only be uploaded by an assigned college counselor.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AdminColors.muted,
                              ),
                            ),
                          ),
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Text(
                            'Need to offer a follow-up session? You can offer a follow-up with a suggested date and time from My Cases after completing this session.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AdminColors.muted,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: submitting
                    ? null
                    : () => Navigator.pop(dialogContext),
                child: Text(canReview ? 'Cancel' : 'Close'),
              ),
              if (canReview)
                FilledButton(
                  onPressed: submitting
                      ? null
                      : () async {
                          if (submitting) return;
                          final rescheduleReason = action == 'rescheduled'
                              ? [
                                  if (reason != 'Other') reason,
                                  customReason.text.trim(),
                                ].where((part) => part.isNotEmpty).join(': ')
                              : null;
                          if (action == 'rescheduled' &&
                              (rescheduleReason == null ||
                                  rescheduleReason.trim().length < 3)) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Enter a reschedule reason of at least 3 characters.',
                                ),
                              ),
                            );
                            return;
                          }
                          if (action == 'completed' &&
                              sessionSummary.text.trim().length < 3) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Enter an internal session summary of at least 3 characters.',
                                ),
                              ),
                            );
                            return;
                          }
                          if (action == 'rescheduled' &&
                              (proposedDate == null || proposedSlot == null)) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Enter a reply and choose an available appointment time.',
                                ),
                              ),
                            );
                            return;
                          }
                          setDialogState(() => submitting = true);
                          try {
                            if (!item.hasScheduleRevision) {
                              await repository
                                  .initializeAppointmentScheduleRevision(
                                    appointmentId: item.id,
                                    scheduledAt: item.scheduledAt,
                                    status: item.lifecycleStatus.value,
                                    exceptionReason: exceptionReasonValue(),
                                  );
                              if (dialogContext.mounted) {
                                Navigator.pop(dialogContext);
                              }
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Appointment prepared. Refresh and review it before confirming.',
                                    ),
                                  ),
                                );
                              }
                              return;
                            }
                            if (action == 'accept') {
                              await repository.changeAppointmentAgreement(
                                item,
                                'accept',
                                agreementRequestId,
                                exceptionReason: exceptionReasonValue(),
                              );
                            } else {
                              // Upload evidence only after the legacy schedule guard.
                              // Reuse the uploaded manifest if a callable retry is needed.
                              if (action == 'completed' &&
                                  canUploadClinicalAttachments &&
                                  uploadedClinicalFiles == null) {
                                uploadedClinicalFiles = await repository
                                    .uploadClinicalEvidenceFiles(
                                      appointmentId: item.id,
                                      files: selectedClinicalFiles,
                                    );
                              }
                              await repository.reviewAppointment(
                                appointmentId: item.id,
                                expectedScheduledAt:
                                    item.scheduledAt.millisecondsSinceEpoch,
                                expectedScheduleRevision: item.scheduleRevision,
                                expectedProposalRevision: item.proposalRevision,
                                expectedStatus: item.lifecycleStatus.value,
                                action: action,
                                reply: action == 'completed'
                                    ? 'Appointment completed.'
                                    : rescheduleReason ?? reason,
                                proposedScheduledAt: proposedSlot?.start,
                                proposedScheduledTime: proposedSlot?.label,
                                rescheduleReason: rescheduleReason,
                                sessionSummary: action == 'completed'
                                    ? sessionSummary.text.trim()
                                    : null,
                                attachments:
                                    action == 'completed' &&
                                        canUploadClinicalAttachments
                                    ? uploadedClinicalFiles ?? const []
                                    : const [],
                                exceptionReason: exceptionReasonValue(),
                              );
                            }
                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                          } catch (error) {
                            if (dialogContext.mounted) {
                              setDialogState(() => submitting = false);
                            }
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    FirebaseErrorMessage.describe(
                                      error,
                                      fallback:
                                          'Unable to update the appointment.',
                                    ),
                                  ),
                                ),
                              );
                            }
                          }
                        },
                  child: submitting
                      ? const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 8),
                            Text('Sending decision…'),
                          ],
                        )
                      : const Text('Send decision'),
                ),
            ],
          ),
          ),
        ),
      ),
    );
  }

  static List<String> _appointmentReasons(String action) => switch (action) {
    'accept' => const ['Accept the student proposed time'],
    'confirmed' => const [
      'Schedule and counselor are available',
      'Appointment approved by PACC',
    ],
    'rescheduled' => const [
      'Counselor schedule conflict',
      'Counselor unavailable',
      'Office schedule adjustment',
      'Emergency office closure',
      'Requested time is unavailable',
      'Other',
    ],
    'no_show' => const ['Student did not attend the confirmed appointment'],
    _ => const ['Counseling session completed'],
  };
}

class _AppointmentListHeader extends StatelessWidget {
  const _AppointmentListHeader({this.hasCheckboxColumn = false});

  final bool hasCheckboxColumn;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    decoration: BoxDecoration(
      color: AdminColors.surfaceMuted,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AdminColors.border),
    ),
    child: Row(
      children: [
        if (hasCheckboxColumn) const SizedBox(width: 48),
        const Expanded(flex: 3, child: Text('STUDENT', style: _listHeaderStyle)),
        const SizedBox(width: 16),
        const Expanded(flex: 2, child: Text('SCHEDULE', style: _listHeaderStyle)),
        const SizedBox(width: 16),
        const Expanded(
          flex: 3,
          child: Text('DEPARTMENT / COURSE', style: _listHeaderStyle),
        ),
        const SizedBox(width: 12),
        const SizedBox(width: 140, child: Text('STATUS', style: _listHeaderStyle)),
        const SizedBox(width: 96, child: Text('ACTION', style: _listHeaderStyle)),
      ],
    ),
  );
}

const _listHeaderStyle = TextStyle(
  color: AdminColors.muted,
  fontSize: 11,
  fontWeight: FontWeight.w700,
  letterSpacing: 0.7,
);

class _AppointmentSectionHeader extends StatelessWidget {
  const _AppointmentSectionHeader({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 19, color: AdminColors.muted),
      const SizedBox(width: 9),
      Text(
        title,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
      ),
    ],
  );
}

class _AppointmentFieldData {
  const _AppointmentFieldData(this.label, this.value);
  final String label;
  final String value;
}

class _AppointmentFieldGrid extends StatelessWidget {
  const _AppointmentFieldGrid({required this.fields});
  final List<_AppointmentFieldData> fields;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth >= 560
          ? (box.maxWidth - 24) / 2
          : box.maxWidth;
      return Wrap(
        spacing: 24,
        runSpacing: 16,
        children: fields
            .map(
              (field) => SizedBox(
                width: width,
                child: _AppointmentField(
                  label: field.label,
                  value: field.value,
                ),
              ),
            )
            .toList(),
      );
    },
  );
}

class _AppointmentField extends StatelessWidget {
  const _AppointmentField({
    required this.label,
    required this.value,
    this.prominent = false,
  });

  final String label;
  final String value;
  final bool prominent;

  @override
  Widget build(BuildContext context) => Container(
    padding: prominent ? const EdgeInsets.all(14) : EdgeInsets.zero,
    decoration: prominent
        ? BoxDecoration(
            color: AdminColors.canvas,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: AdminColors.border),
          )
        : null,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            color: AdminColors.muted,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: .7,
          ),
        ),
        const SizedBox(height: 5),
        SelectableText(
          value.trim().isEmpty ? 'Not provided' : value,
          style: const TextStyle(
            color: AdminColors.ink,
            fontSize: 14,
            height: 1.4,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}

class _AppointmentNotice extends StatelessWidget {
  const _AppointmentNotice({required this.icon, required this.message});
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AdminColors.accentFaint,
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: AdminColors.accentSoft),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(fontSize: 13, height: 1.4),
          ),
        ),
      ],
    ),
  );
}

class PaccScheduleEditorController {
  Future<bool> Function(BuildContext)? _confirmLeave;
  Future<bool> confirmLeave(BuildContext context) =>
      _confirmLeave?.call(context) ?? Future.value(true);
}

class PaccScheduleEditor extends StatefulWidget {
  const PaccScheduleEditor({
    super.key,
    required this.availability,
    required this.onSave,
    this.readOnly = false,
    this.controller,
  });
  final PaccAvailabilityModel availability;
  final bool readOnly;
  final PaccScheduleEditorController? controller;
  final Future<PaccAvailabilitySaveResult> Function(
    PaccAvailabilityModel availability, {
    bool confirmConflicts,
  })
  onSave;

  @override
  State<PaccScheduleEditor> createState() => _PaccScheduleEditorState();
}

class _PaccScheduleEditorState extends State<PaccScheduleEditor> {
  late final Map<int, PaccDaySchedule> _days = Map.of(
    widget.availability.effectiveWeekdays,
  );
  late final List<PaccDateOverride> _overrides = List.of(
    widget.availability.overrides,
  );
  final Set<int> _selectedDays = {};
  final List<TextEditingController> _dialogControllers = [];
  bool _saving = false;
  bool _dirty = false;
  late int _revision = widget.availability.revision;
  String? _saveMessage;
  String? _saveError;
  String? _actionMessage;
  bool _conflictDetected = false;
  static const _names = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
  ];

  @override
  void initState() {
    super.initState();
    widget.controller?._confirmLeave = _confirmLeave;
  }

  @override
  void didUpdateWidget(covariant PaccScheduleEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._confirmLeave = null;
      widget.controller?._confirmLeave = _confirmLeave;
    }
    // Firestore is authoritative.  A clean editor must immediately reflect a
    // revision saved by another authorized portal session; a dirty draft is
    // deliberately retained so a remote update cannot silently discard it.
    if (!_dirty &&
        widget.availability.revision != oldWidget.availability.revision) {
      _days
        ..clear()
        ..addAll(widget.availability.effectiveWeekdays);
      _overrides
        ..clear()
        ..addAll(widget.availability.overrides);
      _revision = widget.availability.revision;
      _saveMessage = 'Schedule up to date';
      _saveError = null;
    }
  }

  @override
  void dispose() {
    widget.controller?._confirmLeave = null;
    for (final controller in _dialogControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _addSpecialOverride([PaccDateOverride? existing]) async {
    final manilaNow = DateTime.now().toUtc().add(const Duration(hours: 8));
    final selected = existing == null
        ? await showDatePicker(
            context: context,
            firstDate: DateTime(manilaNow.year, manilaNow.month, manilaNow.day),
            lastDate: DateTime(2100),
            initialDate: DateTime(
              manilaNow.year,
              manilaNow.month,
              manilaNow.day,
            ),
            helpText: 'Special date',
          )
        : DateTime.parse(existing.date);
    if (selected == null || !mounted) return;
    final date =
        '${selected.year.toString().padLeft(4, '0')}-${selected.month.toString().padLeft(2, '0')}-${selected.day.toString().padLeft(2, '0')}';
    if (!isPaccOverrideDateAllowed(date, DateTime.now())) {
      setState(() => _actionMessage = 'Past special dates cannot be added.');
      return;
    }
    if (existing == null && _overrides.any((item) => item.date == date)) {
      setState(
        () => _actionMessage = 'A special date already exists for $date.',
      );
      return;
    }
    var closed = existing?.closedAllDay ?? true;
    var schedule =
        existing?.schedule ??
        (_days[selected.weekday] ?? PaccDaySchedule.closed);
    final opens = TextEditingController(text: schedule.opensAt);
    final closes = TextEditingController(text: schedule.closesAt);
    final reason = TextEditingController(text: existing?.reason ?? '');
    _dialogControllers.addAll([opens, closes, reason]);
    String? validation;
    final override = await showDialog<PaccDateOverride>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            existing == null ? 'Add special date' : 'Edit special date',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  title: const Text('Closed all day'),
                  value: closed,
                  onChanged: (value) => setDialogState(() => closed = value),
                ),
                if (!closed) ...[
                  PaccTimePickerField(
                    fieldKey: const Key('override-opens'),
                    controller: opens,
                    label: 'Opening time',
                  ),
                  PaccTimePickerField(
                    fieldKey: const Key('override-closes'),
                    controller: closes,
                    label: 'Closing time',
                  ),
                  SwitchListTile(
                    title: const Text('Counselor in office'),
                    value: schedule.presence == CounselorPresence.inOffice,
                    onChanged: (value) => setDialogState(
                      () => schedule = schedule.copyWith(
                        presence: value
                            ? CounselorPresence.inOffice
                            : CounselorPresence.outOfOffice,
                        appointmentsEnabled: value
                            ? schedule.appointmentsEnabled
                            : false,
                      ),
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('Appointments enabled'),
                    value: schedule.appointmentsEnabled,
                    onChanged: schedule.presence != CounselorPresence.inOffice
                        ? null
                        : (value) => setDialogState(
                            () => schedule = schedule.copyWith(
                              appointmentsEnabled: value,
                            ),
                          ),
                  ),
                  SwitchListTile(
                    title: const Text('Walk-ins enabled'),
                    value: schedule.acceptsWalkIns,
                    onChanged: (value) => setDialogState(
                      () => schedule = schedule.copyWith(acceptsWalkIns: value),
                    ),
                  ),
                ],
                TextField(
                  key: const Key('override-reason'),
                  controller: reason,
                  maxLength: 250,
                  decoration: const InputDecoration(labelText: 'Reason'),
                ),
                if (validation != null)
                  Text(validation!, style: const TextStyle(color: Colors.red)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (reason.text.trim().length > 250 ||
                    (!closed &&
                        (!RegExp(
                              r'^([01]\d|2[0-3]):[0-5]\d$',
                            ).hasMatch(opens.text) ||
                            !RegExp(
                              r'^([01]\d|2[0-3]):[0-5]\d$',
                            ).hasMatch(closes.text) ||
                            opens.text.compareTo(closes.text) >= 0))) {
                  setDialogState(
                    () => validation =
                        'Enter an ordered HH:mm range and a reason up to 250 characters.',
                  );
                  return;
                }
                final custom = schedule.copyWith(
                  enabled: true,
                  opensAt: opens.text,
                  closesAt: closes.text,
                  appointmentsEnabled:
                      schedule.presence == CounselorPresence.inOffice
                      ? schedule.appointmentsEnabled
                      : false,
                );
                Navigator.pop(
                  context,
                  PaccDateOverride(
                    date: date,
                    closedAllDay: closed,
                    schedule: closed ? null : custom,
                    reason: reason.text.trim(),
                  ),
                );
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (override != null && mounted) {
      setState(() {
        _overrides.removeWhere((item) => item.date == date);
        _overrides.add(override);
        _overrides.sort((left, right) => left.date.compareTo(right.date));
        _dirty = true;
        _actionMessage = existing == null
            ? 'Special date added. Changes are not published until Save schedule is pressed.'
            : 'Special date updated. Changes are not published until Save schedule is pressed.';
      });
    }
  }

  Future<void> _editDay(int day) async {
    var draft = _days[day]!;
    final opens = TextEditingController(text: draft.opensAt);
    final closes = TextEditingController(text: draft.closesAt);
    _dialogControllers.addAll([opens, closes]);
    String? validation;
    try {
      final applied = await showDialog<PaccDaySchedule>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(_names[day - 1]),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PaccOfficeHoursSelector(
                    value: draft.enabled,
                    onChanged: (value) => setDialogState(
                      () => draft = draft.copyWith(
                        enabled: value,
                        appointmentsEnabled: value
                            ? draft.appointmentsEnabled
                            : false,
                        acceptsWalkIns: value ? draft.acceptsWalkIns : false,
                      ),
                    ),
                  ),
                  PaccTimePickerField(
                    fieldKey: Key('day-$day-opens'),
                    controller: opens,
                    label: 'Opening time',
                  ),
                  PaccTimePickerField(
                    fieldKey: Key('day-$day-closes'),
                    controller: closes,
                    label: 'Closing time',
                  ),
                  RadioGroup<CounselorPresence>(
                    groupValue: draft.presence,
                    onChanged: (value) {
                      if (value == null) {
                        return;
                      }
                      setDialogState(
                        () => draft = draft.copyWith(
                          presence: value,
                          appointmentsEnabled:
                              value == CounselorPresence.inOffice
                              ? draft.appointmentsEnabled
                              : false,
                        ),
                      );
                    },
                    child: const Column(
                      children: [
                        RadioListTile(
                          value: CounselorPresence.inOffice,
                          title: Text('In office'),
                        ),
                        RadioListTile(
                          value: CounselorPresence.outOfOffice,
                          title: Text('Out of office'),
                        ),
                        RadioListTile(
                          value: CounselorPresence.onLeave,
                          title: Text('On leave'),
                        ),
                      ],
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('Appointment booking'),
                    value: draft.appointmentsEnabled,
                    onChanged:
                        !draft.enabled ||
                            draft.presence != CounselorPresence.inOffice
                        ? null
                        : (value) => setDialogState(
                            () => draft = draft.copyWith(
                              appointmentsEnabled: value,
                            ),
                          ),
                  ),
                  SwitchListTile(
                    title: const Text('Walk-in visits'),
                    value: draft.acceptsWalkIns,
                    onChanged: !draft.enabled
                        ? null
                        : (value) => setDialogState(
                            () => draft = draft.copyWith(acceptsWalkIns: value),
                          ),
                  ),
                  if (validation != null)
                    Text(
                      validation!,
                      style: const TextStyle(color: Colors.red),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final valid =
                      RegExp(
                        r'^([01]\d|2[0-3]):[0-5]\d$',
                      ).hasMatch(opens.text) &&
                      RegExp(
                        r'^([01]\d|2[0-3]):[0-5]\d$',
                      ).hasMatch(closes.text) &&
                      opens.text.compareTo(closes.text) < 0;
                  if (!valid) {
                    setDialogState(
                      () => validation =
                          'Opening time must be before closing time.',
                    );
                    return;
                  }
                  Navigator.pop(
                    context,
                    draft.copyWith(
                      opensAt: opens.text,
                      closesAt: closes.text,
                      appointmentsEnabled:
                          draft.enabled &&
                              draft.presence == CounselorPresence.inOffice
                          ? draft.appointmentsEnabled
                          : false,
                      acceptsWalkIns: draft.enabled
                          ? draft.acceptsWalkIns
                          : false,
                    ),
                  );
                },
                child: const Text('Apply'),
              ),
            ],
          ),
        ),
      );
      if (applied != null && mounted) {
        setState(() {
          _days[day] = applied;
          _dirty = true;
          _saveMessage = null;
          _saveError = null;
        });
      }
    } finally {}
  }

  Future<void> _discard() async {
    if (!_dirty) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard schedule changes?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() {
        _days
          ..clear()
          ..addAll(widget.availability.effectiveWeekdays);
        _overrides
          ..clear()
          ..addAll(widget.availability.overrides);
        _dirty = false;
      });
    }
  }

  Future<bool> _confirmLeave(BuildContext context) async {
    if (!_dirty) return true;
    final decision = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Unsaved schedule changes'),
        content: const Text("You have changes that haven't been saved."),
        actions: [
          IconButton(
            tooltip: 'Close',
            onPressed: () => Navigator.pop(dialogContext),
            icon: const Icon(Icons.close),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'discard'),
            child: const Text('Discard changes'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, 'save'),
            child: const Text('Save changes'),
          ),
        ],
      ),
    );
    if (!mounted || decision == null) return false;
    if (decision == 'discard') {
      setState(() {
        _days
          ..clear()
          ..addAll(widget.availability.effectiveWeekdays);
        _overrides
          ..clear()
          ..addAll(widget.availability.overrides);
        _dirty = false;
      });
      return true;
    }
    await _save();
    return !_dirty;
  }

  Future<void> _setMultipleDays() async {
    final selected = <int>{};
    var draft = _days[1] ?? PaccDaySchedule.closed;
    final opens = TextEditingController(text: draft.opensAt);
    final closes = TextEditingController(text: draft.closesAt);
    _dialogControllers.addAll([opens, closes]);
    String? validation;
    final applied = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Set multiple days'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ...List.generate(
                  5,
                  (index) => CheckboxListTile(
                    key: Key('bulk-day-${index + 1}'),
                    title: Text(_names[index]),
                    value: selected.contains(index + 1),
                    onChanged: (value) => setDialogState(
                      () => value == true
                          ? selected.add(index + 1)
                          : selected.remove(index + 1),
                    ),
                  ),
                ),
                PaccOfficeHoursSelector(
                  value: draft.enabled,
                  onChanged: (value) => setDialogState(
                    () => draft = draft.copyWith(
                      enabled: value,
                      appointmentsEnabled: value
                          ? draft.appointmentsEnabled
                          : false,
                      acceptsWalkIns: value ? draft.acceptsWalkIns : false,
                    ),
                  ),
                ),
                PaccTimePickerField(
                  fieldKey: const Key('bulk-opens'),
                  controller: opens,
                  label: 'Opening time',
                ),
                PaccTimePickerField(
                  fieldKey: const Key('bulk-closes'),
                  controller: closes,
                  label: 'Closing time',
                ),
                SwitchListTile(
                  title: const Text('Appointments enabled'),
                  value: draft.appointmentsEnabled,
                  onChanged:
                      !draft.enabled ||
                          draft.presence != CounselorPresence.inOffice
                      ? null
                      : (value) => setDialogState(
                          () => draft = draft.copyWith(
                            appointmentsEnabled: value,
                          ),
                        ),
                ),
                SwitchListTile(
                  title: const Text('Walk-ins enabled'),
                  value: draft.acceptsWalkIns,
                  onChanged: !draft.enabled
                      ? null
                      : (value) => setDialogState(
                          () => draft = draft.copyWith(acceptsWalkIns: value),
                        ),
                ),
                if (validation != null)
                  Text(validation!, style: const TextStyle(color: Colors.red)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final valid =
                    selected.isNotEmpty &&
                    RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(opens.text) &&
                    RegExp(
                      r'^([01]\d|2[0-3]):[0-5]\d$',
                    ).hasMatch(closes.text) &&
                    opens.text.compareTo(closes.text) < 0;
                if (!valid) {
                  setDialogState(
                    () => validation =
                        'Select days and enter an ordered HH:mm range.',
                  );
                  return;
                }
                draft = draft.copyWith(
                  opensAt: opens.text,
                  closesAt: closes.text,
                  appointmentsEnabled:
                      draft.enabled &&
                          draft.presence == CounselorPresence.inOffice
                      ? draft.appointmentsEnabled
                      : false,
                  acceptsWalkIns: draft.enabled ? draft.acceptsWalkIns : false,
                );
                Navigator.pop(context, true);
              },
              child: Text(
                'Apply to ${selected.length} ${selected.length == 1 ? 'day' : 'days'}',
              ),
            ),
          ],
        ),
      ),
    );
    if (applied == true && mounted) {
      setState(() {
        for (final day in selected) {
          _days[day] = draft;
        }
        _dirty = true;
        _saveMessage = null;
        _saveError = null;
        _actionMessage =
            'Multiple days updated. Changes are not published until Save schedule is pressed.';
      });
    }
  }

  Future<void> _save({bool confirmConflicts = false}) async {
    setState(() {
      _saving = true;
      _saveMessage = 'Saving...';
      _saveError = null;
      if (!confirmConflicts) _conflictDetected = false;
    });
    try {
      final result = await widget.onSave(
        _draft,
        confirmConflicts: confirmConflicts,
      );
      if (result.conflicts.isNotEmpty && mounted && !confirmConflicts) {
        setState(() => _conflictDetected = true);
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Schedule conflicts'),
            content: Text(
              '${result.conflicts.length} appointment${result.conflicts.length == 1 ? '' : 's'} conflict with this schedule.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Save anyway'),
              ),
            ],
          ),
        );
        if (confirmed == true && mounted) await _save(confirmConflicts: true);
      } else if (mounted) {
        setState(() {
          _revision = result.revision;
          _dirty = false;
          _saveMessage = 'Schedule saved successfully';
          _saveError = null;
          _conflictDetected = false;
          _actionMessage = 'Schedule saved successfully';
        });
      }
    } catch (error) {
      final isConflict =
          !confirmConflicts &&
          error.toString().contains('upcoming appointments conflict');
      if (isConflict && mounted) {
        setState(() => _conflictDetected = true);
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Schedule conflicts'),
            content: const Text(
              'Upcoming appointments conflict with this schedule. Existing appointments will not be cancelled automatically.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Go Back'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Save anyway'),
              ),
            ],
          ),
        );
        if (confirmed == true && mounted) await _save(confirmConflicts: true);
      } else if (mounted) {
        setState(() {
          _saveError = 'Save failed. Your changes are still available.';
          _saveMessage = null;
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  PaccAvailabilityModel get _draft => PaccAvailabilityModel.v2(
    weekdays: {..._days, 6: PaccDaySchedule.closed, 7: PaccDaySchedule.closed},
    overrides: _overrides,
    notice: widget.availability.notice,
    revision: _revision,
  );

  @override
  Widget build(BuildContext context) => _PolishedPaccScheduleLayout(
    days: _days,
    overrides: _overrides,
    readOnly: widget.readOnly,
    saving: _saving,
    dirty: _dirty,
    status: _saving
        ? 'Saving...'
        : (_conflictDetected
              ? 'Conflict detected'
              : (_actionMessage ??
                    (_dirty
                        ? 'Unsaved changes'
                        : (_saveMessage ?? 'Schedule up to date')))),
    revision: _revision,
    updatedAt: widget.availability.updatedAt,
    saveError: _saveError,
    onEditDay: _editDay,
    onSetMultipleDays: _setMultipleDays,
    onAddSpecialDate: _addSpecialOverride,
    onEditSpecialDate: _addSpecialOverride,
    onRemoveSpecialDate: (override) => setState(() {
      _overrides.remove(override);
      _dirty = true;
      _actionMessage =
          'Special date removed. Changes are not published until Save schedule is pressed.';
    }),
    onDiscard: _discard,
    onSave: _save,
  );

  // Kept temporarily as the unchanged interaction reference while the live
  // widget above provides the responsive presentation.
  // ignore: unused_element
  Widget _legacyBuild(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: 'PACC weekly schedule editor',
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.readOnly) const Text('Read-only schedule'),
          Row(
            children: [
              Expanded(
                child: Text(
                  _saving
                      ? 'Saving...'
                      : (_conflictDetected
                            ? 'Conflict detected'
                            : (_actionMessage ??
                                  (_dirty
                                      ? 'Unsaved changes'
                                      : (_saveMessage ??
                                            'Schedule up to date')))),
                ),
              ),
              Text('Revision $_revision'),
            ],
          ),
          if (widget.availability.updatedAt != null)
            Text(
              'Last updated ${widget.availability.updatedAt!.toLocal()}',
              style: const TextStyle(fontSize: 12),
            ),
          if (_saveError != null)
            Text(_saveError!, style: const TextStyle(color: Colors.red)),
          if (!widget.readOnly)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(_saving ? 'Saving schedule...' : 'Save schedule'),
              ),
            ),
          const SizedBox(height: 8),
          ...List.generate(5, (index) {
            final day = index + 1;
            final schedule = _days[day] ?? PaccDaySchedule.closed;
            return Semantics(
              container: true,
              label: 'Schedule ${_names[index]}',
              child: ListTile(
                title: Text(_names[index]),
                subtitle: Text(
                  schedule.enabled
                      ? '${schedule.opensAt}-${schedule.closesAt} • ${schedule.presence.label} • Appointments ${schedule.appointmentsEnabled ? 'on' : 'off'} • Walk-ins ${schedule.acceptsWalkIns ? 'on' : 'off'}'
                      : 'Closed • Appointments off • Walk-ins off',
                ),
                trailing: widget.readOnly
                    ? null
                    : OutlinedButton(
                        key: Key('edit-day-$day'),
                        onPressed: () => _editDay(day),
                        child: const Text('Edit'),
                      ),
              ),
            );
          }),
          const SizedBox(height: 12),
          const Text('Special dates'),
          ..._overrides.map(
            (override) => ListTile(
              onTap: widget.readOnly
                  ? null
                  : () => _addSpecialOverride(override),
              title: Text(override.date),
              subtitle: Text(
                override.closedAllDay
                    ? 'Closed all day${override.reason.isEmpty ? '' : ' • ${override.reason}'}'
                    : '${override.schedule!.opensAt}-${override.schedule!.closesAt} • ${override.schedule!.presence.label} • Appointments ${override.schedule!.appointmentsEnabled ? 'on' : 'off'} • Walk-ins ${override.schedule!.acceptsWalkIns ? 'on' : 'off'}${override.reason.isEmpty ? '' : ' • ${override.reason}'}',
              ),
              trailing: widget.readOnly
                  ? null
                  : IconButton(
                      tooltip: 'Remove ${override.date}',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => setState(() {
                        _overrides.remove(override);
                        _dirty = true;
                        _actionMessage =
                            'Special date removed. Changes are not published until Save schedule is pressed.';
                      }),
                    ),
            ),
          ),
          if (!widget.readOnly)
            TextButton.icon(
              onPressed: _addSpecialOverride,
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('Add special date'),
            ),
          if (!widget.readOnly)
            Wrap(
              children: [
                ...List.generate(
                  0,
                  (index) => Semantics(
                    label: 'Select ${_names[index]}',
                    child: Checkbox(
                      value: _selectedDays.contains(index + 1),
                      onChanged: (value) => setState(
                        () => value == true
                            ? _selectedDays.add(index + 1)
                            : _selectedDays.remove(index + 1),
                      ),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _setMultipleDays,
                  child: const Text('Set multiple days'),
                ),
              ],
            ),
          ...List.generate(0, (index) {
            final day = index + 1;
            final schedule = _days[day] ?? PaccDaySchedule.closed;
            return Semantics(
              label: 'Schedule ${_names[index]}',
              child: SwitchListTile(
                title: Text(_names[index]),
                subtitle: Text(
                  schedule.enabled
                      ? '${schedule.opensAt}–${schedule.closesAt}'
                      : 'Closed',
                ),
                value: schedule.enabled,
                onChanged: widget.readOnly
                    ? null
                    : (enabled) => setState(
                        () => _days[day] = schedule.copyWith(
                          enabled: enabled,
                          appointmentsEnabled: enabled
                              ? schedule.appointmentsEnabled
                              : false,
                          acceptsWalkIns: enabled
                              ? schedule.acceptsWalkIns
                              : false,
                        ),
                      ),
              ),
            );
          }),
          const SizedBox(height: 12),
          if (!widget.readOnly && _dirty)
            TextButton(
              onPressed: _discard,
              child: const Text('Discard changes'),
            ),
        ],
      ),
    ),
  );
}

class _PolishedPaccScheduleLayout extends StatelessWidget {
  const _PolishedPaccScheduleLayout({
    required this.days,
    required this.overrides,
    required this.readOnly,
    required this.saving,
    required this.dirty,
    required this.status,
    required this.revision,
    required this.updatedAt,
    required this.saveError,
    required this.onEditDay,
    required this.onSetMultipleDays,
    required this.onAddSpecialDate,
    required this.onEditSpecialDate,
    required this.onRemoveSpecialDate,
    required this.onDiscard,
    required this.onSave,
  });

  final Map<int, PaccDaySchedule> days;
  final List<PaccDateOverride> overrides;
  final bool readOnly;
  final bool saving;
  final bool dirty;
  final String status;
  final int revision;
  final DateTime? updatedAt;
  final String? saveError;
  final Future<void> Function(int) onEditDay;
  final Future<void> Function() onSetMultipleDays;
  final Future<void> Function([PaccDateOverride?]) onAddSpecialDate;
  final Future<void> Function([PaccDateOverride?]) onEditSpecialDate;
  final ValueChanged<PaccDateOverride> onRemoveSpecialDate;
  final Future<void> Function() onDiscard;
  final Future<void> Function() onSave;

  @override
  Widget build(BuildContext context) {
    final actions = readOnly
        ? const SizedBox.shrink()
        : Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: dirty && !saving ? onDiscard : null,
                child: const Text('Discard changes'),
              ),
              FilledButton.icon(
                onPressed: saving ? null : onSave,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: Text(saving ? 'Saving schedule...' : 'Save schedule'),
              ),
            ],
          );
    final weekly = _PaccScheduleSection(
      title: 'Weekly Schedule',
      subtitle: 'Define office hours and availability for each weekday.',
      action: readOnly
          ? null
          : OutlinedButton.icon(
              onPressed: onSetMultipleDays,
              icon: const Icon(Icons.edit_calendar_outlined, size: 18),
              label: const Text('Set multiple days'),
            ),
      child: PaccWeeklyScheduleTable(
        days: days,
        readOnly: readOnly,
        onEditDay: onEditDay,
      ),
    );
    final special = _PaccScheduleSection(
      title: 'Special Dates',
      subtitle: 'Override the weekly schedule for specific dates.',
      action: readOnly
          ? null
          : OutlinedButton.icon(
              onPressed: onAddSpecialDate,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add special date'),
            ),
      child: overrides.isEmpty
          ? const _PaccSpecialDatesEmpty()
          : Column(
              children: overrides
                  .map(
                    (item) => _PaccSpecialDateSummary(
                      dateOverride: item,
                      readOnly: readOnly,
                      onEdit: () => onEditSpecialDate(item),
                      onDelete: () => onRemoveSpecialDate(item),
                    ),
                  )
                  .toList(),
            ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'PACC weekly schedule editor',
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (readOnly) ...[
              const _PaccStatusChip(label: 'Read-only schedule'),
              const SizedBox(height: 12),
            ],
            Align(alignment: Alignment.centerRight, child: actions),
            const SizedBox(height: 20),
            LayoutBuilder(
              builder: (context, constraints) => constraints.maxWidth >= 1100
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 7, child: weekly),
                        const SizedBox(width: 20),
                        Expanded(flex: 3, child: special),
                      ],
                    )
                  : Column(
                      children: [weekly, const SizedBox(height: 20), special],
                    ),
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AdminColors.surfaceMuted,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AdminColors.border),
              ),
              child: Wrap(
                spacing: 10,
                runSpacing: 6,
                children: [
                  _PaccStatusChip(label: status),
                  if (updatedAt != null)
                    Text(
                      'Last updated ${_paccDateTime(updatedAt!)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AdminColors.muted,
                      ),
                    ),
                  if (saveError != null)
                    Text(
                      saveError!,
                      style: const TextStyle(fontSize: 12, color: Colors.red),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaccScheduleSection extends StatelessWidget {
  const _PaccScheduleSection({
    required this.title,
    required this.subtitle,
    required this.child,
    this.action,
  });
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AdminColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final heading = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AdminColors.muted,
                  ),
                ),
              ],
            );
            if (action case final Widget sectionAction) {
              if (constraints.maxWidth >= 560) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: heading),
                    const SizedBox(width: 16),
                    sectionAction,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [heading, const SizedBox(height: 12), sectionAction],
              );
            }
            return heading;
          },
        ),
        const SizedBox(height: 16),
        child,
      ],
    ),
  );
}

class _PaccStatusChip extends StatelessWidget {
  const _PaccStatusChip({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: AdminColors.surfaceMuted,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AdminColors.border),
    ),
    child: Text(
      label,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );
}

class _PaccSpecialDatesEmpty extends StatelessWidget {
  const _PaccSpecialDatesEmpty();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'No special dates yet',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        SizedBox(height: 4),
        Text(
          'Add an override for holidays, events, or temporary schedule changes.',
          style: TextStyle(color: AdminColors.muted),
        ),
      ],
    ),
  );
}

class _PaccSpecialDateSummary extends StatelessWidget {
  const _PaccSpecialDateSummary({
    required this.dateOverride,
    required this.readOnly,
    required this.onEdit,
    required this.onDelete,
  });
  final PaccDateOverride dateOverride;
  final bool readOnly;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context) {
    final date = DateTime.tryParse(dateOverride.date);
    final schedule = dateOverride.schedule;
    return InkWell(
      onTap: readOnly ? null : onEdit,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AdminColors.surfaceMuted,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AdminColors.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 50,
              padding: const EdgeInsets.symmetric(vertical: 7),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AdminColors.border),
              ),
              child: date == null
                  ? Text(
                      dateOverride.date,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 10),
                    )
                  : Column(
                      children: [
                        Text(
                          _paccMonth(date.month),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${date.day}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${date.year}',
                          style: const TextStyle(fontSize: 10),
                        ),
                      ],
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dateOverride.date,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AdminColors.muted,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    dateOverride.closedAllDay
                        ? 'Closed all day'
                        : 'Custom schedule',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (!dateOverride.closedAllDay && schedule != null) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _PaccStatusChip(
                          label: _paccRange(
                            schedule.opensAt,
                            schedule.closesAt,
                          ),
                        ),
                        _PaccStatusChip(
                          label: _paccPresence(schedule.presence),
                        ),
                        _PaccStatusChip(
                          label:
                              'Appointments ${schedule.appointmentsEnabled ? 'on' : 'off'}',
                        ),
                        _PaccStatusChip(
                          label:
                              'Walk-ins ${schedule.acceptsWalkIns ? 'on' : 'off'}',
                        ),
                      ],
                    ),
                  ],
                  if (dateOverride.reason.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      dateOverride.reason,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                  if (!readOnly) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 2,
                      children: [
                        Tooltip(
                          message: 'Edit ${dateOverride.date}',
                          child: TextButton.icon(
                            onPressed: onEdit,
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('Edit'),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove ${dateOverride.date}',
                          icon: const Icon(Icons.delete_outline, size: 18),
                          onPressed: onDelete,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _paccRange(String opens, String closes) =>
    '${_paccTime(opens)} – ${_paccTime(closes)}';
String _paccTime(String value) {
  final parts = value.split(':');
  final hour = int.tryParse(parts.first) ?? 0;
  final minute = parts.length > 1 ? parts[1] : '00';
  final displayHour = (hour % 12 == 0 ? 12 : hour % 12).toString().padLeft(
    2,
    '0',
  );
  return '$displayHour:$minute ${hour >= 12 ? 'PM' : 'AM'}';
}

String _paccMonth(int month) => const [
  'JAN',
  'FEB',
  'MAR',
  'APR',
  'MAY',
  'JUN',
  'JUL',
  'AUG',
  'SEP',
  'OCT',
  'NOV',
  'DEC',
][month - 1];
String _paccPresence(CounselorPresence presence) => switch (presence) {
  CounselorPresence.inOffice => 'In office',
  CounselorPresence.outOfOffice => 'Out of office',
  CounselorPresence.onLeave => 'On leave',
};
String _paccDateTime(DateTime value) =>
    '${_paccMonth(value.month)} ${value.day}, ${value.year} • ${_paccTime('${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}')}';

class _AvailabilityPage extends StatefulWidget {
  const _AvailabilityPage({required this.repository, required this.controller});
  final AdminPortalRepository repository;
  final PaccScheduleEditorController controller;

  @override
  State<_AvailabilityPage> createState() => _AvailabilityPageState();
}

class _AvailabilityPageState extends State<_AvailabilityPage> {
  late Stream<PaccAvailabilityModel?> _availabilityStream;

  @override
  void initState() {
    super.initState();
    _availabilityStream = widget.repository.watchPaccAvailability();
  }

  @override
  void didUpdateWidget(covariant _AvailabilityPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.repository, oldWidget.repository)) {
      _availabilityStream = widget.repository.watchPaccAvailability();
    }
  }

  @override
  Widget build(BuildContext context) => _Page(
    title: 'Schedule',
    subtitle:
        'Set office hours, counselor availability, appointments, and walk-ins.',
    child: StreamBuilder<PaccAvailabilityModel?>(
      stream: _availabilityStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _AccessPanel();
        }
        final value =
            snapshot.data ??
            const PaccAvailabilityModel(
              openDays: [1, 2, 3, 4, 5],
              opensAt: '08:00',
              closesAt: '17:00',
              presence: CounselorPresence.inOffice,
              acceptsWalkIns: true,
            );
        return Container(
          padding: const EdgeInsets.all(28),
          decoration: _box,
          child: PaccScheduleEditor(
            availability: value,
            controller: widget.controller,
            readOnly:
                !widget.repository.currentAccessRole.canAccessClinicalData,
            onSave: widget.repository.savePaccAvailability,
          ),
        );
      },
    ),
  );
}

class _AssessmentsPage extends StatelessWidget {
  const _AssessmentsPage({required this.repository});
  final AdminPortalRepository repository;

  @override
  Widget build(BuildContext context) => _Page(
    title: 'Assessment',
    subtitle: 'Review Quick and Full Assessment results',
    child: AdminAssessmentResultsPage(repository: repository),
  );
}

class _CompactSummaryStrip extends StatelessWidget {
  const _CompactSummaryStrip({
    required this.values,
    this.selected,
    this.onSelected,
  });
  final Map<String, int> values;
  final String? selected;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: _box,
    child: LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxWidth < 620;
        return Wrap(
          children: values.entries
              .map(
                (entry) => SizedBox(
                  width: compact
                      ? box.maxWidth / 2
                      : box.maxWidth / values.length,
                  child: Material(
                    color: entry.key == selected
                        ? AdminColors.accentFaint
                        : Colors.transparent,
                    child: InkWell(
                      key: ValueKey('summary-filter-${entry.key}'),
                      onTap: onSelected == null
                          ? null
                          : () => onSelected!(entry.key),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 16,
                        ),
                        decoration: const BoxDecoration(
                          border: Border(
                            right: BorderSide(color: AdminColors.border),
                            bottom: BorderSide(color: AdminColors.border),
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              '${entry.value}',
                              style: const TextStyle(
                                fontSize: 24,
                                height: 1,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                entry.key,
                                style: TextStyle(
                                  color: entry.key == selected
                                      ? AdminColors.ink
                                      : AdminColors.muted,
                                  fontSize: 12,
                                  fontWeight: entry.key == selected
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    ),
  );
}

class AdminInquiriesPage extends StatefulWidget {
  const AdminInquiriesPage({
    super.key,
    required this.repository,
    this.initialSection = CounselorInquirySection.messages,
    this.seenController,
  });
  final AdminPortalRepository repository;
  final CounselorInquirySection initialSection;
  final PortalBadgeSeenController? seenController;
  @override
  State<AdminInquiriesPage> createState() => _AdminInquiriesPageState();
}

int _inquiryStatusOrder(AdminInquiryModel item) {
  if (item.status == InquiryStatus.resolved) return 2;
  if (item.isAcknowledged ||
      item.firstResponseAt != null ||
      item.status == InquiryStatus.inProgress) {
    return 1;
  }
  return 0;
}

String _inquiryDisplayStatusLabel(
  AdminInquiryModel item, {
  InquiryStatus? overrideStatus,
}) {
  final status = overrideStatus ?? item.status;
  if (status == InquiryStatus.resolved) return 'Resolved';
  if (status == InquiryStatus.pending &&
      !item.isAcknowledged &&
      item.firstResponseAt == null) {
    return 'New';
  }
  return 'Pending';
}

String _inquiryDisplayStatusKey(
  AdminInquiryModel item, {
  InquiryStatus? overrideStatus,
}) {
  final status = overrideStatus ?? item.status;
  if (status == InquiryStatus.resolved) return 'resolved';
  if (status == InquiryStatus.pending &&
      !item.isAcknowledged &&
      item.firstResponseAt == null) {
    return 'pending';
  }
  return 'in_progress';
}

class _AdminInquiriesPageState extends State<AdminInquiriesPage> {
  int _streamEpoch = 0;
  // Summary tile the queue is filtered by: Total, New, Pending or Resolved.
  String _statusFilter = 'Total';
  bool _showTestingServiceTab = false;
  late Stream<List<AdminInquiryModel>> _badgeInquiriesStream;
  StreamSubscription<List<AdminInquiryModel>>? _badgeSub;
  List<AdminInquiryModel> _latestInquiries = const [];

  bool get _isAdminReadOnly =>
      widget.repository.isSuperAdmin ||
      widget.repository.currentAccessRole == AccessRole.admin;

  late Stream<List<AdminInquiryModel>> _serviceInquiriesStream;

  @override
  void initState() {
    super.initState();
    _serviceInquiriesStream = _watchForRole();
    _initInquiryBadgeStream();
  }

  @override
  void didUpdateWidget(covariant AdminInquiriesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository ||
        oldWidget.seenController != widget.seenController) {
      _serviceInquiriesStream = _watchForRole();
      _initInquiryBadgeStream();
    }
  }

  @override
  void dispose() {
    _badgeSub?.cancel();
    _badgeSub = null;
    super.dispose();
  }

  void _markVisibleTabSeen() {
    final seen = widget.seenController;
    if (!mounted || seen == null || !_isAdminReadOnly) return;
    final visible = _latestInquiries.where(isAdminVisibleInquiry);
    final activeItems = _showTestingServiceTab
        ? visible.where((item) => item.isTestingService)
        : visible.where((item) => !item.isTestingService);
    seen.markInquiriesSeen(activeItems);
  }

  void _initInquiryBadgeStream() {
    _badgeSub?.cancel();
    _badgeSub = null;
    _latestInquiries = const [];
    try {
      _badgeInquiriesStream = _watchForRole()
          .handleError((_, _) {})
          .asBroadcastStream();
      _badgeSub = _badgeInquiriesStream.listen((items) {
        if (!mounted) return;
        _latestInquiries = items;
        if (_isAdminReadOnly && widget.seenController != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _markVisibleTabSeen();
          });
        }
      }, onError: (_, _) {});
    } catch (_) {
      _badgeInquiriesStream = Stream<List<AdminInquiryModel>>.value(
        const [],
      ).asBroadcastStream();
    }
  }

  Widget _subTabBadge({required bool testingOnly, required Key badgeKey}) {
    Widget buildFromItems(List<AdminInquiryModel> items) {
      final scoped = _isAdminReadOnly
          ? items.where(isAdminVisibleInquiry).toList()
          : items;
      final seen = _isAdminReadOnly ? widget.seenController : null;
      final count = seen != null
          ? seen.countUnseenInquiries(scoped, testingOnly: testingOnly)
          : scoped.where((item) {
              if (testingOnly) {
                if (!item.isTestingService) return false;
                final st =
                    item.testingSchedule?.status ??
                    TestingScheduleStatus.awaitingSchedule;
                return st == TestingScheduleStatus.awaitingSchedule ||
                    st == TestingScheduleStatus.rescheduleRequested;
              }
              return !item.isTestingService &&
                  item.status == InquiryStatus.pending;
            }).length;
      if (count < 1) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(left: 8),
        child: UnreadCountBadge(key: badgeKey, count: count),
      );
    }

    return StreamBuilder<List<AdminInquiryModel>>(
      stream: _badgeInquiriesStream,
      builder: (context, snapshot) {
        final items = snapshot.data ?? const <AdminInquiryModel>[];
        final seen = widget.seenController;
        if (seen == null) return buildFromItems(items);
        return ListenableBuilder(
          listenable: seen,
          builder: (context, _) => buildFromItems(items),
        );
      },
    );
  }

  bool get _isOperationalStaff =>
      !widget.repository.isSuperAdmin &&
      widget.repository.currentAccessRole == AccessRole.portalStaff;

  Stream<List<AdminInquiryModel>> _watchForRole() {
    if (widget.repository.isSuperAdmin ||
        widget.repository.currentAccessRole == AccessRole.counselor) {
      return widget.repository.watchInquiries();
    }
    if (widget.repository.currentAccessRole == AccessRole.portalStaff) {
      return widget.repository.watchInquiryStatuses();
    }
    return Stream.error(
      StateError('Inquiry access is limited to authorized PACC staff.'),
    );
  }

  static bool _isUnauthorizedError(Object? error) {
    if (error == null) return false;
    if (error is StateError) return true;
    final code = FirebaseErrorMessage.codeOf(error);
    return code == 'permission-denied' || code == 'unauthenticated';
  }

  void _openInquiry(AdminInquiryModel inquiry) {
    if (_isAdminReadOnly) {
      widget.seenController?.markInquiriesSeen([inquiry]);
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InquiryDetailScreen(
          inquiry: inquiry,
          repository: widget.repository,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _Page(
    title: 'Inquiries',
    subtitle:
        canShowCounselorMessagingInInquiries(
          widget.repository.currentAccessRole,
        )
        ? 'Student messages, Testing Service requests, and other PACC service inquiries.'
        : _isOperationalStaff
        ? 'Monitor assigned operational inquiry status and Testing Service requests.'
        : 'Review inquiries and Testing Service requests processed by counselors.',
    child:
        canShowCounselorMessagingInInquiries(
          widget.repository.currentAccessRole,
        )
        ? CounselorInquiryWorkspace(
            messages: const CounselorMessagesPage(embedded: true),
            messagesBadge: const CounselorInboxUnreadBadge(
              margin: EdgeInsets.only(left: 8),
            ),
            otherServicesBadge: _subTabBadge(
              testingOnly: false,
              badgeKey: const ValueKey('inquiries-tab-badge-other'),
            ),
            testingServiceBadge: _subTabBadge(
              testingOnly: true,
              badgeKey: const ValueKey('inquiries-tab-badge-testing'),
            ),
            otherServices: _buildServiceInquiries(),
            testingService: AdminTestingServicePage(
              repository: widget.repository,
              onOpenInquiry: _openInquiry,
              embedded: true,
            ),
            initialSection: widget.initialSection,
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<bool>(
                  key: const ValueKey('admin-inquiries-view-toggle'),
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: false,
                      icon: const Icon(Icons.inbox_outlined),
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Flexible(
                            child: Text(
                              'All Inquiries',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          _subTabBadge(
                            testingOnly: false,
                            badgeKey: const ValueKey(
                              'inquiries-tab-badge-other',
                            ),
                          ),
                        ],
                      ),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: const Icon(Icons.fact_check_outlined),
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Flexible(
                            child: Text(
                              'Testing Service',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          _subTabBadge(
                            testingOnly: true,
                            badgeKey: const ValueKey(
                              'inquiries-tab-badge-testing',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  selected: {_showTestingServiceTab},
                  onSelectionChanged: (selected) {
                    setState(() => _showTestingServiceTab = selected.single);
                    if (_isAdminReadOnly && widget.seenController != null) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        _markVisibleTabSeen();
                      });
                    }
                  },
                ),
              ),
              const SizedBox(height: 16),
              if (_showTestingServiceTab)
                AdminTestingServicePage(
                  repository: widget.repository,
                  onOpenInquiry: _openInquiry,
                  embedded: true,
                )
              else
                _buildServiceInquiries(),
            ],
          ),
  );

  Widget _buildServiceInquiries() => KeyedSubtree(
    key: ValueKey(_streamEpoch),
    child: StreamBuilder<List<AdminInquiryModel>>(
      stream: _serviceInquiriesStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          if (_isUnauthorizedError(snapshot.error)) {
            return const _AccessPanel();
          }
          return _InquiryUnavailablePanel(
            title: 'Inquiries could not be loaded',
            message: FirebaseErrorMessage.describe(
              snapshot.error!,
              fallback: 'Unable to load inquiry statuses right now.',
            ),
            onRetry: () => setState(() {
              _streamEpoch++;
              _serviceInquiriesStream = _watchForRole();
            }),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          );
        }
        final rawAll = snapshot.data ?? const <AdminInquiryModel>[];
        final all = widget.repository.isSuperAdmin
            ? rawAll.where(isAdminVisibleInquiry).toList()
            : rawAll;
        // Deterministic queue order: New first, Pending second,
        // Resolved last, newest within each group.
        final items =
            all
                .where(
                  (item) =>
                      _statusFilter == 'Total' ||
                      _inquiryDisplayStatusLabel(item) == _statusFilter,
                )
                .toList()
              ..sort((a, b) {
            final orderCompare = _inquiryStatusOrder(
              a,
            ).compareTo(_inquiryStatusOrder(b));
            if (orderCompare != 0) return orderCompare;
            return b.createdAt.compareTo(a.createdAt);
          });
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InquiryBackfillButton(repository: widget.repository),
            const SizedBox(height: 10),
            InquiryOverduePanel(
              repository: widget.repository,
              inquiries: all,
              onOpen: _openInquiry,
            ),
            const SizedBox(height: 10),
            _CompactSummaryStrip(
              values: widget.repository.isSuperAdmin
                  ? {
                      'Total': all.length,
                      'Resolved': all
                          .where((item) => item.status == InquiryStatus.resolved)
                          .length,
                    }
                  : {
                      'Total': all.length,
                      'New': all
                          .where(
                            (item) =>
                                item.status == InquiryStatus.pending &&
                                !item.isAcknowledged &&
                                item.firstResponseAt == null,
                          )
                          .length,
                      'Pending': all
                          .where(
                            (item) =>
                                (item.status == InquiryStatus.pending &&
                                    (item.isAcknowledged ||
                                        item.firstResponseAt != null)) ||
                                item.status == InquiryStatus.inProgress,
                          )
                          .length,
                      'Resolved': all
                          .where((item) => item.status == InquiryStatus.resolved)
                          .length,
                    },
              selected: _statusFilter,
              onSelected: (value) => setState(() => _statusFilter = value),
            ),
            const SizedBox(height: 14),
            _InquiryList(
              items: items,
              selected: null,
              onSelect: _openInquiry,
              filteredEmpty: all.isNotEmpty && items.isEmpty
                  ? 'No ${_statusFilter.toLowerCase()} inquiries.'
                  : null,
              operationalEmpty: _isOperationalStaff && all.isEmpty,
              adminEmpty: widget.repository.isSuperAdmin && all.isEmpty,
            ),
          ],
        );
      },
    ),
  );
}

class _InquiryList extends StatelessWidget {
  const _InquiryList({
    required this.items,
    required this.selected,
    required this.onSelect,
    this.operationalEmpty = false,
    this.adminEmpty = false,
    this.filteredEmpty,
  });
  final List<AdminInquiryModel> items;
  final String? filteredEmpty;
  final AdminInquiryModel? selected;
  final ValueChanged<AdminInquiryModel> onSelect;
  final bool operationalEmpty;
  final bool adminEmpty;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return _EmptyPanel(
        message: filteredEmpty != null
            ? filteredEmpty!
            : operationalEmpty
            ? 'No inquiry status items are currently assigned to you for monitoring.'
            : adminEmpty
            ? 'No counselor-processed inquiries are ready for administrator review yet.'
            : 'No inquiries have been submitted yet.',
      );
    }
    return Container(
      decoration: _box,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 15, 16, 12),
            child: Text(
              'Inquiry queue',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ),
          const Divider(height: 1),
          for (var index = 0; index < items.length; index++) ...[
            _InquiryQueueRow(
              item: items[index],
              selected: items[index].id == selected?.id,
              onTap: () => onSelect(items[index]),
            ),
            if (index < items.length - 1) const Divider(height: 1),
          ],
        ],
      ),
    );
  }
}

class _InquiryQueueRow extends StatelessWidget {
  const _InquiryQueueRow({
    required this.item,
    required this.selected,
    required this.onTap,
  });
  final AdminInquiryModel item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected ? AdminColors.accentFaint : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(
                  color: _statusColor(_inquiryDisplayStatusKey(item)),
                  shape: BoxShape.circle,
                  border: Border.all(color: AdminColors.border),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            item.isOperationalProjection
                                ? (item.operationalLabel.isNotEmpty
                                      ? item.operationalLabel
                                      : item.typeLabel)
                                : item.subject,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _date(item.createdAt),
                          style: const TextStyle(
                            color: AdminColors.muted,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.isOperationalProjection
                          ? (item.collegeId.isEmpty
                                ? 'College: Pending triage'
                                : 'College assigned')
                          : item.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AdminColors.muted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.isOperationalProjection
                          ? 'Operational status only — student identity, message, and form responses are restricted.'
                          : (item.message.trim().isEmpty
                                ? 'No message provided.'
                                : item.message),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, height: 1.4),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _Tag(
                          label: _inquiryDisplayStatusLabel(item),
                          color: _statusColor(_inquiryDisplayStatusKey(item)),
                        ),
                        _Tag(
                          label: item.category,
                          color: AdminColors.surfaceMuted,
                        ),
                        InquiryRoutingBadge(inquiry: item),
                      ],
                    ),
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right, size: 20),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class InquiryDetailScreen extends StatefulWidget {
  const InquiryDetailScreen({
    super.key,
    required this.inquiry,
    required this.repository,
  });

  final AdminInquiryModel inquiry;
  final AdminPortalRepository repository;

  @override
  State<InquiryDetailScreen> createState() => _InquiryDetailScreenState();
}

class _InquiryDetailScreenState extends State<InquiryDetailScreen> {
  int _streamEpoch = 0;
  late Stream<List<AdminInquiryModel>> _inquiriesStream;

  @override
  void initState() {
    super.initState();
    _inquiriesStream = _watchForRole();
  }

  @override
  void didUpdateWidget(covariant InquiryDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.repository, oldWidget.repository)) {
      _inquiriesStream = _watchForRole();
    }
  }

  bool get _isOperationalStaff =>
      !widget.repository.isSuperAdmin &&
      widget.repository.currentAccessRole == AccessRole.portalStaff;

  Stream<List<AdminInquiryModel>> _watchForRole() {
    if (widget.repository.isSuperAdmin ||
        widget.repository.currentAccessRole == AccessRole.counselor) {
      return widget.repository.watchInquiries();
    }
    if (widget.repository.currentAccessRole == AccessRole.portalStaff) {
      return widget.repository.watchInquiryStatuses();
    }
    return Stream.error(
      StateError('Inquiry access is restricted to assigned PACC staff.'),
    );
  }

  static bool _isUnauthorizedError(Object? error) {
    if (error == null) return false;
    if (error is StateError) return true;
    final code = FirebaseErrorMessage.codeOf(error);
    return code == 'permission-denied' || code == 'unauthenticated';
  }

  bool get _hasInitialAccess {
    if (widget.repository.isSuperAdmin) return true;
    final role = widget.repository.currentAccessRole;
    final uid = widget.repository.currentUserId;
    if (uid == null) return false;
    if (role == AccessRole.counselor) {
      return !widget.inquiry.isOperationalProjection &&
          widget.inquiry.assigneeIds.contains(uid);
    }
    if (role == AccessRole.portalStaff) {
      return widget.inquiry.isOperationalProjection &&
          widget.inquiry.monitoringStaffIds.contains(uid);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AdminColors.canvas,
    appBar: AppBar(
      toolbarHeight: 68,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _isOperationalStaff
                ? 'Operational inquiry status'
                : 'Inquiry details',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            _isOperationalStaff
                ? 'Review sanitized operational inquiry status and receipt confirmation.'
                : 'Review the submitted message, form responses, and case status.',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AdminColors.muted,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    ),
    body: KeyedSubtree(
      key: ValueKey(_streamEpoch),
      child: StreamBuilder<List<AdminInquiryModel>>(
        stream: _inquiriesStream,
        builder: (context, snapshot) {
          Widget? body;
          if (snapshot.hasError) {
            if (_isUnauthorizedError(snapshot.error)) {
              body = const _InquiryAccessRevokedPanel(
                title: 'Unable to access this inquiry',
                message:
                    'You do not have permission to view this inquiry or your session access changed.',
              );
            } else {
              body = _InquiryUnavailablePanel(
                title: 'Inquiry status unavailable',
                message: FirebaseErrorMessage.describe(
                  snapshot.error!,
                  fallback: 'Unable to load this inquiry right now.',
                ),
                onRetry: () => setState(() {
                  _streamEpoch++;
                  _inquiriesStream = _watchForRole();
                }),
              );
            }
          } else if (snapshot.hasData) {
            AdminInquiryModel? current;
            for (final item in snapshot.data!) {
              if (item.id == widget.inquiry.id) {
                current = item;
                break;
              }
            }
            if (current == null) {
              body = const _InquiryAccessRevokedPanel(
                title: 'Inquiry no longer assigned to you',
                message:
                    'This inquiry was reassigned or removed from your queue. Details and case actions are hidden.',
              );
            } else {
              body = _InquiryDetails(
                item: current,
                repository: widget.repository,
                onUpdated: () {},
              );
            }
          } else if (!_hasInitialAccess) {
            body = const _InquiryAccessRevokedPanel(
              title: 'Inquiry access restricted',
              message:
                  'Only assigned PACC staff and the super-administrator may view this inquiry.',
            );
          } else {
            body = _InquiryDetails(
              item: widget.inquiry,
              repository: widget.repository,
              onUpdated: () {},
            );
          }
          return SingleChildScrollView(
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).width < 600 ? 16 : 28,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: body,
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _InquiryUnavailablePanel extends StatelessWidget {
  const _InquiryUnavailablePanel({
    required this.title,
    required this.message,
    required this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(24),
    decoration: _box,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.cloud_off_outlined, color: AdminColors.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          message,
          style: const TextStyle(color: AdminColors.muted, height: 1.45),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: const Text('Retry'),
        ),
      ],
    ),
  );
}

class _InquiryAccessRevokedPanel extends StatelessWidget {
  const _InquiryAccessRevokedPanel({
    required this.title,
    required this.message,
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(24),
    decoration: _box,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.lock_outline, color: AdminColors.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          message,
          style: const TextStyle(color: AdminColors.muted, height: 1.45),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back),
          label: const Text('Back to inquiries'),
        ),
      ],
    ),
  );
}

class _InquiryDetails extends StatefulWidget {
  const _InquiryDetails({
    required this.item,
    required this.repository,
    required this.onUpdated,
  });
  final AdminInquiryModel? item;
  final AdminPortalRepository repository;
  final VoidCallback onUpdated;

  @override
  State<_InquiryDetails> createState() => _InquiryDetailsState();
}

class _InquiryDetailsState extends State<_InquiryDetails> {
  bool _acknowledging = false;
  bool _resolving = false;
  bool _previewingPdf = false;
  bool _downloadingPdf = false;
  String? _resolvedInquiryId;

  @override
  void didUpdateWidget(covariant _InquiryDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldItem = oldWidget.item;
    final nextItem = widget.item;
    if (oldItem?.id != nextItem?.id) {
      _resolvedInquiryId = null;
      return;
    }
    if (nextItem != null &&
        nextItem.id == _resolvedInquiryId &&
        (nextItem.status == InquiryStatus.resolved ||
            (oldItem != null &&
                nextItem.routingRevision > oldItem.routingRevision &&
                nextItem.status != InquiryStatus.resolved))) {
      _resolvedInquiryId = null;
    }
  }

  bool _isAdminTestingReadOnly(AdminInquiryModel item) =>
      item.isTestingService &&
      (widget.repository.isSuperAdmin ||
          widget.repository.currentAccessRole == AccessRole.admin);

  bool _canResolveInquiry(AdminInquiryModel item) {
    if (item.isOperationalProjection) return false;
    if (_isAdminTestingReadOnly(item)) return false;
    if (widget.repository.isSuperAdmin) return true;
    if (item.isTakenOver) return false;
    final uid = widget.repository.currentUserId;
    return widget.repository.currentAccessRole == AccessRole.counselor &&
        uid != null &&
        item.assigneeIds.contains(uid);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    if (item == null) {
      return const _EmptyPanel(
        message: 'Select an inquiry to view its details.',
      );
    }
    final isOperationalOnly =
        item.isOperationalProjection ||
        (!widget.repository.isSuperAdmin &&
            widget.repository.currentAccessRole == AccessRole.portalStaff);
    final effectiveStatus = _resolvedInquiryId == item.id
        ? InquiryStatus.resolved
        : item.status;
    final effectiveItem =
        effectiveStatus == InquiryStatus.resolved &&
            item.status != InquiryStatus.resolved
        ? item.copyWith(status: InquiryStatus.resolved)
        : item;
    return Container(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 18 : 22),
      decoration: _box,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AdminStatusBadge.fromStatus(
                domain: AdminStatusDomain.inquiry,
                status: _inquiryDisplayStatusKey(
                  effectiveItem,
                  overrideStatus: effectiveStatus,
                ),
                labelOverride: _inquiryDisplayStatusLabel(
                  effectiveItem,
                  overrideStatus: effectiveStatus,
                ),
              ),
              _Tag(label: item.category, color: AdminColors.surfaceMuted),
              Text(
                _date(item.createdAt),
                style: const TextStyle(
                  color: AdminColors.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            isOperationalOnly
                ? (item.operationalLabel.isNotEmpty
                      ? item.operationalLabel
                      : item.typeLabel)
                : item.subject,
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontSize: 20),
          ),
          const SizedBox(height: 16),
          if (isOperationalOnly)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AdminColors.surfaceMuted,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: AdminColors.border),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.shield_outlined,
                    size: 18,
                    color: AdminColors.muted,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Sanitized operational view. Student identity, submitted message, form responses, forwarding notes, and PDF export are restricted to assigned counselors and the super-administrator.',
                      style: TextStyle(
                        color: AdminColors.muted,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            _InquirySender(item: item),
            const Divider(height: 34),
            const _InquirySectionHeading(
              icon: Icons.chat_bubble_outline,
              title: 'Message',
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: AdminColors.canvas,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: AdminColors.border),
              ),
              child: SelectableText(
                item.message.trim().isEmpty
                    ? 'No message was provided.'
                    : item.message,
                style: const TextStyle(fontSize: 14, height: 1.55),
              ),
            ),
            if (item.isFormSubmission) ...[
              const Divider(height: 34),
              const _InquirySectionHeading(
                icon: Icons.description_outlined,
                title: 'Form responses',
              ),
              const SizedBox(height: 12),
              _InquiryResponseGrid(
                responses:
                    item.isTestingService &&
                        item.testingDocuments != null &&
                        !item.testingDocuments!.isEmpty
                    ? _filterTestingFormData(item.formData)
                    : item.formData,
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _previewingPdf || _downloadingPdf
                        ? null
                        : _previewPdf,
                    icon: _previewingPdf
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.preview_outlined),
                    label: Text(
                      _previewingPdf ? 'Preparing preview…' : 'PDF preview',
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _previewingPdf || _downloadingPdf
                        ? null
                        : _downloadPdf,
                    icon: _downloadingPdf
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_outlined),
                    label: Text(
                      _downloadingPdf ? 'Preparing PDF…' : 'Download PDF',
                    ),
                  ),
                ],
              ),
            ],
            if (item.isTestingService) ...[
              const Divider(height: 34),
              TestingServiceSchedulePanel(
                inquiry: effectiveItem,
                repository: widget.repository,
              ),
            ],
            const Divider(height: 34),
            InquiryReplyThread(
              inquiry: effectiveItem,
              repository: widget.repository,
            ),
          ],
          const Divider(height: 34),
          InquiryRoutingPanel(
            inquiry: effectiveItem,
            repository: widget.repository,
            onChanged: widget.onUpdated,
          ),
          if (!_isAdminTestingReadOnly(item)) ...[
            const Divider(height: 34),
            const _InquirySectionHeading(
              icon: Icons.task_alt_outlined,
              title: 'Case actions',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed:
                      item.isAcknowledged ||
                          effectiveStatus == InquiryStatus.resolved ||
                          (item.isTakenOver && !widget.repository.isSuperAdmin) ||
                          _acknowledging ||
                          _resolving
                      ? null
                      : () => _acknowledge(context),
                  icon: Icon(
                    item.isAcknowledged
                        ? Icons.check_circle_outline
                        : Icons.mark_email_read_outlined,
                  ),
                  label: Text(
                    item.isAcknowledged
                        ? 'Receipt confirmed'
                        : effectiveStatus == InquiryStatus.resolved
                        ? 'Resolved'
                        : _acknowledging
                        ? 'Confirming…'
                        : 'Confirm Receipt',
                  ),
                ),
                if (effectiveStatus != InquiryStatus.resolved &&
                    (item.isAcknowledged || item.firstResponseAt != null) &&
                    _canResolveInquiry(item))
                  FilledButton.icon(
                    onPressed: _resolving || _acknowledging
                        ? null
                        : () => _confirmAndResolve(context),
                    icon: _resolving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_circle_outline),
                    label: Text(
                      _resolving ? 'Marking as resolved…' : 'Mark as Resolved',
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _acknowledge(BuildContext context) async {
    if (_acknowledging || _resolving) return;
    setState(() => _acknowledging = true);
    try {
      await widget.repository.acknowledgeInquiry(
        widget.item!.id,
        expectedRevision: widget.item!.routingRevision,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Receipt confirmed. Inquiry status is now Pending.'),
          ),
        );
      }
    } catch (error, stackTrace) {
      FirebaseErrorMessage.log(
        error,
        stackTrace,
        area: 'inquiry_acknowledge_failed',
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_inquiryActionError(error, 'confirm receipt')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _acknowledging = false);
    }
  }

  Future<void> _confirmAndResolve(BuildContext context) async {
    final item = widget.item;
    if (item == null ||
        _resolving ||
        _acknowledging ||
        _resolvedInquiryId == item.id ||
        item.status == InquiryStatus.resolved ||
        !(item.isAcknowledged || item.firstResponseAt != null) ||
        !_canResolveInquiry(item)) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Mark inquiry as resolved?'),
        content: const Text(
          'This will update the inquiry status to Resolved. Make sure the student\'s concern has been addressed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Mark as Resolved'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !context.mounted) return;
    final current = widget.item;
    if (current == null ||
        current.id != item.id ||
        _resolvedInquiryId == current.id ||
        current.status == InquiryStatus.resolved ||
        !(current.isAcknowledged || current.firstResponseAt != null) ||
        _resolving) {
      return;
    }
    setState(() => _resolving = true);
    try {
      await widget.repository.resolveInquiry(
        current.id,
        expectedRevision: current.routingRevision,
      );
      if (mounted) {
        setState(() => _resolvedInquiryId = current.id);
      }
      widget.onUpdated();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Inquiry marked as resolved.')),
        );
      }
    } catch (error, stackTrace) {
      FirebaseErrorMessage.log(
        error,
        stackTrace,
        area: 'inquiry_resolve_failed',
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _inquiryActionError(error, 'mark inquiry as resolved'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  String _inquiryActionError(Object error, String action) =>
      FirebaseErrorMessage.describe(error, fallback: 'Unable to $action.');

  Future<void> _previewPdf() async {
    if (_previewingPdf || _downloadingPdf) return;
    setState(() => _previewingPdf = true);
    try {
      await InquiryPdfService.preview(widget.item!);
    } finally {
      if (mounted) setState(() => _previewingPdf = false);
    }
  }

  Future<void> _downloadPdf() async {
    if (_previewingPdf || _downloadingPdf) return;
    setState(() => _downloadingPdf = true);
    try {
      await InquiryPdfService.download(widget.item!);
    } finally {
      if (mounted) setState(() => _downloadingPdf = false);
    }
  }
}

class _InquirySectionHeading extends StatelessWidget {
  const _InquirySectionHeading({required this.icon, required this.title});
  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 18, color: AdminColors.muted),
      const SizedBox(width: 8),
      Text(
        title,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
      ),
    ],
  );
}

class _InquirySender extends StatelessWidget {
  const _InquirySender({required this.item});
  final AdminInquiryModel item;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AdminColors.accentFaint,
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: AdminColors.accentSoft),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 19,
          backgroundColor: AdminColors.accentSoft,
          child: Text(
            item.displayName.trim().isEmpty
                ? '?'
                : item.displayName.trim()[0].toUpperCase(),
            style: const TextStyle(
              color: AdminColors.ink,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.displayName,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              SelectableText(
                item.studentIdentityLabel,
                style: const TextStyle(color: AdminColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 5),
              Text(
                _formalLabel(item.role ?? 'User'),
                style: const TextStyle(color: AdminColors.muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Map<String, dynamic> _filterTestingFormData(Map<String, dynamic> raw) {
  const hiddenDocKeys = {
    'endorsement letter',
    'official receipt (php 250)',
    'admission requirements',
  };
  return {
    for (final entry in raw.entries)
      if (!hiddenDocKeys.contains(entry.key.trim().toLowerCase()))
        entry.key: entry.value,
  };
}

class _InquiryResponseGrid extends StatelessWidget {
  const _InquiryResponseGrid({required this.responses});
  final Map<String, dynamic> responses;

  @override
  Widget build(BuildContext context) {
    if (responses.isEmpty) {
      return const Text(
        'No structured responses were included.',
        style: TextStyle(color: AdminColors.muted, fontSize: 12),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth >= 620
            ? (box.maxWidth - 12) / 2
            : box.maxWidth;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: responses.entries
              .map(
                (response) => SizedBox(
                  width: width,
                  child: Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: AdminColors.canvas,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AdminColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _formalLabel(response.key).toUpperCase(),
                          style: const TextStyle(
                            color: AdminColors.muted,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .6,
                          ),
                        ),
                        const SizedBox(height: 5),
                        SelectableText(
                          response.value?.toString().trim().isNotEmpty == true
                              ? response.value.toString()
                              : 'Not provided',
                          style: const TextStyle(fontSize: 12, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _ProfilePage extends StatefulWidget {
  const _ProfilePage({required this.repository});
  final AdminPortalRepository repository;
  @override
  State<_ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<_ProfilePage> {
  final name = TextEditingController();
  final email = TextEditingController();
  final phone = TextEditingController();
  Map<String, dynamic> _profile = const {};
  bool _profileLoading = true;
  bool _savingProfile = false;
  String? _profileError;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) setState(() => _profileLoading = false);
      return;
    }
    try {
      final profile = await widget.repository.getOwnProfile(user.uid);
      if (!mounted) return;
      final firstName = profile?['firstName']?.toString().trim() ?? '';
      final lastName = profile?['lastName']?.toString().trim() ?? '';
      final storedName = profile?['name']?.toString().trim() ?? '';
      final resolvedName = [
        firstName,
        lastName,
      ].where((part) => part.isNotEmpty).join(' ');
      final phoneNumber = profile?['phone']?.toString().trim() ?? '';
      setState(() {
        _profile = profile ?? const {};
        name.text = resolvedName.isNotEmpty
            ? resolvedName
            : (storedName.isNotEmpty ? storedName : user.displayName ?? '');
        email.text = user.email ?? profile?['email']?.toString() ?? '';
        phone.text = phoneNumber;
        _profileLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _profileLoading = false;
        _profileError = 'Profile details could not be loaded.';
        name.text = user.displayName ?? '';
        email.text = user.email ?? '';
      });
    }
  }

  String get _roleLabel {
    final role = _profile['approvedRole'] ?? _profile['accessRole'];
    return switch (role?.toString()) {
      'counselor' => 'Counselor',
      'portalStaff' || 'staff' => 'PACC Staff',
      'admin' => 'Administrator',
      _ => switch (widget.repository.currentAccessRole) {
        AccessRole.counselor => 'Counselor',
        AccessRole.portalStaff => 'PACC Staff',
        AccessRole.admin => 'Administrator',
        AccessRole.appUser => 'Portal User',
      },
    };
  }

  Future<void> _saveProfile(String userId) async {
    final fullName = name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (fullName.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid name before saving.')),
      );
      return;
    }
    final parts = fullName.split(' ');
    setState(() => _savingProfile = true);
    try {
      await widget.repository.updateOwnProfile(userId, {
        'name': fullName,
        'firstName': parts.first,
        'lastName': parts.skip(1).join(' '),
        'phone': phone.text.trim(),
        'updatedAt': DateTime.now(),
      });
      if (!mounted) return;
      setState(() {
        _profile = {
          ..._profile,
          'name': fullName,
          'firstName': parts.first,
          'lastName': parts.skip(1).join(' '),
          'phone': phone.text.trim(),
        };
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile changes saved successfully.')),
      );
    } catch (error, stackTrace) {
      FirebaseErrorMessage.log(
        error,
        stackTrace,
        area: 'Profile update failed.',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            FirebaseErrorMessage.describe(
              error,
              fallback: 'Profile changes could not be saved. Please try again.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const _Page(
        title: 'Profile Settings',
        subtitle: 'Manage your account information and preferences',
        child: _AccessPanel(),
      );
    }
    return _Page(
      title: 'Profile Settings',
      subtitle: 'Manage your account information and preferences',
      child: LayoutBuilder(
        builder: (context, box) {
          final stacked = box.maxWidth < 900;
          final profileWidth = stacked ? box.maxWidth : 300.0;
          final formWidth = stacked ? box.maxWidth : box.maxWidth - 324;
          return Wrap(
            spacing: 24,
            runSpacing: 18,
            children: [
              Container(
                width: profileWidth,
                padding: const EdgeInsets.all(28),
                decoration: _box,
                child: Column(
                  children: [
                    const CircleAvatar(
                      radius: 54,
                      backgroundColor: AdminColors.accentSoft,
                      child: Icon(
                        Icons.person_outline,
                        color: AdminColors.ink,
                        size: 54,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      _profileLoading
                          ? 'Loading profile…'
                          : (name.text.isEmpty ? 'MindMate User' : name.text),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 26,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      user.email ?? '',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AdminColors.muted),
                    ),
                    const SizedBox(height: 10),
                    Chip(label: Text(_roleLabel)),
                    if (_profileError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _profileError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AdminColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(
                width: formWidth,
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: _box,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Personal information',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          if (!_profileLoading &&
                              _profile['employeeId'] != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Employee ID: ${_profile['employeeId']}',
                              style: const TextStyle(color: AdminColors.muted),
                            ),
                          ],
                          const SizedBox(height: 35),
                          LayoutBuilder(
                            builder: (context, fieldBox) {
                              final fieldWidth = fieldBox.maxWidth >= 780
                                  ? (fieldBox.maxWidth - 20) / 2
                                  : fieldBox.maxWidth;
                              return Wrap(
                                spacing: 30,
                                runSpacing: 22,
                                children: [
                                  SizedBox(
                                    width: fieldWidth,
                                    child: TextField(
                                      controller: name,
                                      decoration: const InputDecoration(
                                        labelText: 'Full name',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: fieldWidth,
                                    child: TextField(
                                      controller: email,
                                      readOnly: true,
                                      decoration: const InputDecoration(
                                        labelText: 'Email',
                                        helperText:
                                            'Account email cannot be changed here.',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: fieldWidth,
                                    child: TextField(
                                      controller: phone,
                                      decoration: const InputDecoration(
                                        labelText: 'Phone number',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 28),
                          Center(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: _yellow,
                              ),
                              onPressed: _savingProfile
                                  ? null
                                  : () => _saveProfile(user.uid),
                              child: _savingProfile
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('Save Changes'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: _box,
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Change Password',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          SizedBox(height: 22),
                          TextField(
                            enabled: false,
                            decoration: InputDecoration(
                              labelText: 'Available after admin authentication',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ResponsiveTable extends StatelessWidget {
  const _ResponsiveTable({required this.columns, required this.rows});
  final List<String> columns;
  final List<List<Object>> rows;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: box.maxWidth),
        child: DataTable(
          columns: columns
              .map(
                (c) => DataColumn(
                  label: Text(
                    c,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              )
              .toList(),
          rows: rows
              .map(
                (row) => DataRow(
                  cells: row
                      .map(
                        (cell) =>
                            DataCell(cell is Widget ? cell : Text('$cell')),
                      )
                      .toList(),
                ),
              )
              .toList(),
        ),
      ),
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.color});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
    ),
  );
}

class _AccessPanel extends StatelessWidget {
  const _AccessPanel();
  @override
  Widget build(BuildContext context) => const _EmptyPanel(
    message:
        'Live admin data requires an authenticated Firebase user with an admin or counselor role.',
  );
}

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(32),
    decoration: _box,
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: const TextStyle(color: AdminColors.muted),
    ),
  );
}

String _date(DateTime? date) => date == null
    ? '-'
    : '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
String _formalLabel(String value) {
  switch (value.toLowerCase().trim()) {
    case 'pending':
    case 'requested':
      return 'Pending review';
    case 'reschedule_required':
      return 'Schedule adjustment needed';
    case 'reschedule_proposed':
      return 'Schedule update pending';
    case 'declined':
      return 'Schedule adjustment needed';
    case 'no_show':
    case 'noshow':
      return 'Did Not Attend';
    default:
      return value
          .replaceAllMapped(
            RegExp(r'([a-z])([A-Z])'),
            (match) => '${match.group(1)} ${match.group(2)}',
          )
          .replaceAll('_', ' ')
          .split(' ')
          .where((word) => word.isNotEmpty)
          .map(
            (word) =>
                '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
          )
          .join(' ');
  }
}

Color _statusColor(String status) =>
    switch (status.toLowerCase().replaceAll(' ', '_')) {
      'resolved' || 'complete' => const Color(0xFF8ED77B),
      'in_progress' || 'confirmed' => _purple,
      _ => const Color(0xFFFFE8A7),
    };
final _box = BoxDecoration(
  color: AdminColors.surface,
  borderRadius: BorderRadius.circular(10),
  border: Border.all(color: AdminColors.border),
);

class _DialogControllerScope extends StatefulWidget {
  const _DialogControllerScope({
    required this.controllers,
    required this.child,
  });

  final List<TextEditingController> controllers;
  final Widget child;

  @override
  State<_DialogControllerScope> createState() => _DialogControllerScopeState();
}

class _DialogControllerScopeState extends State<_DialogControllerScope> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

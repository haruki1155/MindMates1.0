import 'dart:async';
import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../../../providers/assessment_provider.dart';
import '../../../providers/appointment_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/mood_provider.dart';
import '../../../providers/notification_provider.dart';
import '../../../providers/report_provider.dart';
import '../../../providers/user_provider.dart';
import '../../mood/config/mood_v2_feature_flag.dart';
import '../../mood/domain/mood_v2_analytics.dart';
import '../../mood/screens/mood_journey_screen.dart';
import '../domain/home_streak_source.dart';
import '../../../repositories/assessment_repository.dart';
import '../../../repositories/user_repository.dart';
import '../../../routes/route_names.dart';
import '../../quick_assessment/models/quick_assessment_models.dart';
import '../../counseling/screens/pacc_counseling_screen.dart';
import '../../counseling/screens/student_inquiries_screen.dart';
import '../../counseling/widgets/counselor_unread_badges.dart';
import '../../counseling/widgets/appointment_details_sheet.dart';
import '../../../models/appointment_model.dart';
import '../../../models/profile_roles.dart';
import '../../../services/firebase/app_notification_service.dart';
import '../../../models/pacc_availability_model.dart';
import '../../../repositories/pacc_availability_repository.dart';
import '../../notifications/screens/notifications_screen.dart';
import '../../announcements/screens/announcements_screen.dart';
import '../../notifications/widgets/appointment_notification_banner.dart';
import '../models/home_dashboard_data.dart';
import '../widgets/home_dashboard_widgets.dart';
import '../widgets/home_greeting.dart';
import 'home_appointment_calendar_screen.dart';

VoidCallback? selfCareReminderActionForMessage(
  BuildContext context,
  RemoteMessage message,
) {
  final route = RouteNames.selfCareReminderRoute(
    message.data['type']?.toString() ?? '',
  );
  if (route == null) return null;
  return () => Navigator.of(context).pushNamed(route);
}

enum _HomeNavDestination { today, services, appointments, secretChat, messages }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.data, DateTime Function()? nowProvider})
    : _nowProvider = nowProvider ?? DateTime.now;

  final HomeDashboardData? data;
  final DateTime Function() _nowProvider;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

String formatPaccClock(String hhMm) {
  final parts = hhMm.split(':');
  if (parts.length != 2) return hhMm;
  final hour24 = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour24 == null || minute == null) return hhMm;
  final period = hour24 >= 12 ? 'PM' : 'AM';
  final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
  return '$hour12:${minute.toString().padLeft(2, '0')} $period';
}

String formatPaccHoursLabel(PaccDaySchedule schedule) => schedule.enabled
    ? 'Hours today: ${formatPaccClock(schedule.opensAt)} – ${formatPaccClock(schedule.closesAt)} PHT'
    : 'Hours today: Closed';

class PaccHomeScheduleStatus extends StatelessWidget {
  const PaccHomeScheduleStatus({
    super.key,
    required this.availability,
    required this.now,
    required this.onViewMore,
    required this.onViewDetail,
  });

  final PaccAvailabilityModel? availability;
  final DateTime now;
  final VoidCallback onViewMore;
  final VoidCallback onViewDetail;

  @override
  Widget build(BuildContext context) {
    if (availability == null) {
      return HomeAnnouncementCard(
        sectionTitle: 'PACC Office Status',
        badge: 'PACC',
        hoursLabel: 'Hours: Not yet published',
        message: 'PACC office availability has not been published yet.',
        onViewMore: onViewMore,
        onViewDetail: onViewDetail,
      );
    }
    final resolved = availability!.resolveScheduleAt(now);
    final unavailableCounselor =
        resolved.schedule.presence != CounselorPresence.inOffice;
    final badge = !resolved.isOfficeOpen
        ? 'CLOSED'
        : unavailableCounselor
        ? 'OPEN — COUNSELOR UNAVAILABLE'
        : resolved.canBookAppointments
        ? 'OPEN — APPOINTMENTS AVAILABLE'
        : 'OPEN — APPOINTMENTS UNAVAILABLE';
    final hoursLabel = formatPaccHoursLabel(resolved.schedule);
    final message = !resolved.isOfficeOpen
        ? 'Office is closed. ${resolved.closureReason ?? ''}'.trim()
        : unavailableCounselor
        ? 'Office is open. Counselor is unavailable; appointments cannot be booked. ${resolved.acceptsWalkIns ? 'Walk-ins are accepted.' : 'Walk-ins are unavailable.'}'
        : 'Office is open. ${resolved.canBookAppointments ? 'Appointments are available.' : 'Appointments are unavailable.'} ${resolved.acceptsWalkIns ? 'Walk-ins are accepted.' : 'Walk-ins are unavailable.'}';
    return HomeAnnouncementCard(
      sectionTitle: 'PACC Office Status',
      badge: badge,
      hoursLabel: hoursLabel,
      message: message,
      isOpen: resolved.isOfficeOpen,
      onViewMore: onViewMore,
      onViewDetail: onViewDetail,
    );
  }
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  Timer? _moodMidnight;
  void _scheduleMoodMidnight() {
    _moodMidnight?.cancel();
    final now = widget._nowProvider().toUtc();
    // Midnight is one of these, so the mood refresh still fires; the others
    // move the greeting and thought question along while the app stays open.
    final next = nextHomeGreetingChange(now);
    _moodMidnight = Timer(next.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _scheduleMoodMidnight();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
      _scheduleMoodMidnight();
    }
  }

  final ScrollController _scrollController = ScrollController();
  final AppNotificationService _notifications = AppNotificationService();

  bool _showBottomNav = true;
  bool _isOpeningAssessment = false;
  _HomeNavDestination _activeDestination = _HomeNavDestination.today;
  String? _loadedBackendUserId;
  String? _loadedAppointmentUserId;
  bool _appointmentBookingRequested = false;
  String? _pendingAppointmentId;
  bool _handledInitialNavigation = false;
  final Set<String> _shownForegroundEvents = <String>{};

  HomeDashboardData get _data => widget.data ?? HomeDashboardData.mock();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMoodMidnight();
    _scrollController.addListener(_handleScroll);
  }

  @override
  void dispose() {
    _moodMidnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _notifications.dispose();
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_handledInitialNavigation &&
        ModalRoute.of(context)?.settings.arguments == true) {
      _handledInitialNavigation = true;
      _activeDestination = _HomeNavDestination.appointments;
    }
    final userId = _currentUserId();
    if (userId == null || userId.isEmpty) return;

    if (_loadedBackendUserId != userId) {
      _loadedBackendUserId = userId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _notifications
            .initializeForUser(
              userId,
              onAppointmentOpened: _openAppointmentFromNotification,
              onInquiryOpened: _openInquiryFromNotification,
              onSelfCareReminderOpened: _openSelfCareReminderFromNotification,
              onForumOpened: _openForumFromNotification,
              onAnnouncementOpened: _openAnnouncementFromNotification,
              onForegroundMessage: _showForegroundNotification,
            )
            .catchError((_) {});
        _readProviderOrNull<NotificationProvider>(context)?.loadForUser(userId);
        _readProviderOrNull<UserProvider>(
          context,
        )?.recordActivity(userId, UserActivityType.appOpen);
        final moodProvider = _readProviderOrNull<MoodProvider>(context);
        moodProvider?.loadRecentMoods(userId);
        if (MoodV2FeatureFlag.homeRead) {
          moodProvider?.loadMoodV2History(userId, now: widget._nowProvider());
        }
        final reportProvider = _readProviderOrNull<ReportProvider>(context);
        if (reportProvider == null) return;
        reportProvider.loadLatestReport(userId).then((_) {
          if (!mounted) return;
          reportProvider.ensureWeeklyPlaceholder(userId);
        });
      });
    }

    final appointmentProvider = _readProviderOrNull<AppointmentProvider>(
      context,
    );
    if (appointmentProvider != null && _loadedAppointmentUserId != userId) {
      _loadedAppointmentUserId = userId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) appointmentProvider.loadAppointments(userId);
      });
    }
  }

  void _openAppointmentFromNotification(String appointmentId) {
    if (!mounted) return;
    setState(() {
      _activeDestination = _HomeNavDestination.appointments;
      _showBottomNav = true;
      _appointmentBookingRequested = false;
      _pendingAppointmentId = appointmentId;
    });
    final provider = _readProviderOrNull<AppointmentProvider>(context);
    final userId = _currentUserId();
    if (userId != null) provider?.loadAppointments(userId);
  }

  void _openInquiryFromNotification(String inquiryId) {
    if (!mounted) return;
    final trimmedId = inquiryId.trim();
    final userId = _currentUserId()?.trim();
    if (trimmedId.isEmpty || userId == null || userId.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            StudentInquiryDetailScreen(inquiryId: trimmedId, userId: userId),
      ),
    );
  }

  void _openSelfCareReminderFromNotification(String reminderType) {
    if (!mounted) return;
    final route = RouteNames.selfCareReminderRoute(reminderType);
    if (route != null) Navigator.of(context).pushNamed(route);
  }

  void _openForumFromNotification(String postId, String? forumTopic) {
    if (!mounted) return;
    Navigator.of(context).pushNamed(
      RouteNames.secretChat,
      arguments: <String, String?>{
        if (postId.trim().isNotEmpty) 'postId': postId.trim(),
        if (forumTopic != null && forumTopic.trim().isNotEmpty)
          'forumTopic': forumTopic.trim(),
      },
    );
  }

  void _openAnnouncementFromNotification(String announcementId) {
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnnouncementsScreen(
          populationRole: _readProviderOrNull<UserProvider>(
            context,
          )?.user?.effectivePopulationRole,
        ),
      ),
    );
  }

  void _showForegroundNotification(RemoteMessage message) {
    if (!mounted) return;
    final title = message.notification?.title ?? 'MindMate update';
    final body = message.notification?.body ?? 'You have a new notification.';
    final announcementId =
        message.data['announcementId']?.toString().trim() ?? '';
    final postId = message.data['postId']?.toString().trim() ?? '';
    final forumTopic = message.data['forumTopic']?.toString().trim();
    final inquiryId = message.data['inquiryId']?.toString().trim() ?? '';
    final appointmentId =
        message.data['appointmentId']?.toString().trim() ?? '';
    final reminderType =
        message.data['type']?.toString().trim().toLowerCase() ?? '';
    final reminderAction = selfCareReminderActionForMessage(context, message);
    final eventId =
        message.messageId ??
        '$announcementId|$postId|$appointmentId|$inquiryId|$reminderType|$title|$body';
    if (!_shownForegroundEvents.add(eventId)) return;
    VoidCallback? onView;
    if (announcementId.isNotEmpty ||
        reminderType.startsWith('announcement_')) {
      onView = () => _openAnnouncementFromNotification(announcementId);
    } else if (postId.isNotEmpty || reminderType.startsWith('forum_')) {
      onView = () => _openForumFromNotification(postId, forumTopic);
    } else if (inquiryId.isNotEmpty) {
      onView = () => _openInquiryFromNotification(inquiryId);
    } else if (appointmentId.isNotEmpty) {
      onView = () => _openAppointmentFromNotification(appointmentId);
    } else if (reminderAction != null) {
      onView = reminderAction;
    }
    showAppointmentNotificationBanner(
      context,
      title: title,
      message: body,
      appointmentId: appointmentId.isEmpty ? null : appointmentId,
      onView: onView,
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _dashboardDataFromProviders(context);
    final assessmentProvider = context.watch<AssessmentProvider>();
    _watchProviderOrNull<AuthProvider>(context);
    final appointmentProvider = _watchProviderOrNull<AppointmentProvider>(
      context,
    );
    final unreadNotifications =
        _watchProviderOrNull<NotificationProvider>(context)?.unreadCount ?? 0;
    final user = _userFor(data, assessmentProvider);
    final nextAppointment = _nextAppointment(
      appointmentProvider?.appointments ?? const [],
    );
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = screenWidth < 360 ? 12.0 : 18.0;

    return Scaffold(
      backgroundColor: HomePalette.background,
      body: Stack(
        children: [
          const Positioned.fill(child: HomeDashboardBackground()),
          SafeArea(
            bottom: false,
            child: _activeDestination == _HomeNavDestination.appointments
                ? Padding(
                    padding: EdgeInsets.only(
                      bottom: 96 + MediaQuery.paddingOf(context).bottom,
                    ),
                    child: PaccCounselingScreen(
                      key: ValueKey(
                        'appointments_$_appointmentBookingRequested',
                      ),
                      startBooking: _appointmentBookingRequested,
                      initialAppointmentId: _pendingAppointmentId,
                      nowProvider: widget._nowProvider,
                      showBottomNavigation: false,
                    ),
                  )
                : CustomScrollView(
                    controller: _scrollController,
                    physics: const BouncingScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          28,
                          horizontalPadding,
                          124,
                        ),
                        sliver: SliverList.list(
                          children: [
                            HomeAnimatedSection(
                              delay: 70,
                              child: HomeWelcomeCard(
                                user: user,
                                onNotificationTap: _openNotifications,
                                unreadNotificationCount: unreadNotifications,
                                onCalendarTap: _openAppointmentCalendar,
                                onProfileTap: _openProfile,
                                now: widget._nowProvider(),
                              ),
                            ),
                            const SizedBox(height: 12),
                            HomeAnimatedSection(
                              delay: 74,
                              child: HomeStreakCard(
                                data: data.streak,
                                onTap: () => _onStreakTap(data.streak),
                                onViewRecap: () => _openMoodJourney(
                                  milestoneDays: data.streak?.days,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            HomeAnimatedSection(
                              delay: 78,
                              child: StreamBuilder<PaccAvailabilityModel?>(
                                stream: Firebase.apps.isEmpty
                                    ? const Stream<
                                        PaccAvailabilityModel?
                                      >.empty()
                                    : PaccAvailabilityRepository()
                                          .watchCurrent(),
                                builder: (context, snapshot) {
                                  final availability = snapshot.data;
                                  return PaccHomeScheduleStatus(
                                    availability: availability,
                                    now: widget._nowProvider(),
                                    onViewMore: () => _showAvailabilityDetails(
                                      availability,
                                      widget._nowProvider(),
                                    ),
                                    onViewDetail: () =>
                                        _showAvailabilityDetails(
                                          availability,
                                          widget._nowProvider(),
                                        ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 14),
                            HomeWideButton(
                              label: 'Announcements',
                              icon: Icons.campaign_outlined,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => AnnouncementsScreen(
                                    populationRole:
                                        _readProviderOrNull<UserProvider>(
                                          context,
                                        )?.user?.effectivePopulationRole,
                                  ),
                                ),
                              ),
                            ),
                            if (appointmentProvider != null) ...[
                              const SizedBox(height: 14),
                              const Text(
                                'Upcoming Appointments',
                                style: HomeTextStyles.sectionTitle,
                              ),
                              const SizedBox(height: 8),
                              HomeAnimatedSection(
                                delay: 95,
                                child: _HomeAppointmentPreview(
                                  appointment: nextAppointment,
                                  isLoading:
                                      appointmentProvider.isLoading &&
                                      appointmentProvider.appointments.isEmpty,
                                  errorMessage:
                                      appointmentProvider.errorMessage,
                                  onOpen: _openAppointmentCalendar,
                                  onBook: _openAppointmentBooking,
                                  onRetry: () {
                                    final userId = _currentUserId();
                                    if (userId != null) {
                                      appointmentProvider.loadAppointments(
                                        userId,
                                      );
                                    }
                                  },
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            HomeAnimatedSection(
                              delay: 110,
                              child: HomeAssessmentBanner(
                                data: data.assessment,
                                onStart: _openStudentAssessment,
                              ),
                            ),
                            const SizedBox(height: HomeMetrics.sectionGap),
                            HomeAnimatedSection(
                              delay: 120,
                              child: HomePaccServicesSection(
                                services: data.services,
                                onOpen: (_) => _openServices(),
                                onViewAll: _openServices,
                              ),
                            ),
                            const SizedBox(height: HomeMetrics.sectionGap),
                            HomeAnimatedSection(
                              delay: 170,
                              child: HomeDailyInsightsSection(
                                insights: data.insights,
                                affirmation: data.affirmation,
                                onOpen: _openPlaceholder,
                                nowProvider: widget._nowProvider,
                              ),
                            ),
                            const SizedBox(height: HomeMetrics.sectionGap),
                            HomeAnimatedSection(
                              delay: 220,
                              child: HomeMentalHealthCheckCard(
                                data: data.mentalHealthCheck,
                                onStart: _openStudentAssessment,
                                onViewSummary: () => Navigator.of(
                                  context,
                                ).pushNamed(RouteNames.mentalHealthReport),
                              ),
                            ),
                            const SizedBox(height: 14),
                            HomeAnimatedSection(
                              delay: 245,
                              child: HomeCounselorCard(
                                onContact: _openAppointmentBooking,
                              ),
                            ),
                            const SizedBox(height: HomeMetrics.sectionGap),
                            HomeAnimatedSection(
                              delay: 270,
                              child: HomeResourcesSection(
                                resources: data.resources,
                                onOpen: _openResource,
                                onSeeAll: () => Navigator.of(
                                  context,
                                ).pushNamed(RouteNames.mentalHealthInsights),
                              ),
                            ),
                            const SizedBox(height: HomeMetrics.sectionGap),
                            HomeAnimatedSection(
                              delay: 320,
                              child: HomeToolkitSection(
                                items: data.toolkitItems,
                                onOpen: _openPlaceholder,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 8,
            child: _HomeBottomNav(
              isVisible: _showBottomNav,
              activeDestination: _activeDestination,
              onDestinationSelected: _handleNavDestination,
            ),
          ),
        ],
      ),
    );
  }

  HomeDashboardData _dashboardDataFromProviders(BuildContext context) {
    final base = _data;
    final user = context.watch<UserProvider>().user;
    final latestReport = _watchProviderOrNull<ReportProvider>(
      context,
    )?.latestReport;
    final moodProvider = _watchProviderOrNull<MoodProvider>(context);
    final moods = moodProvider?.moods ?? const [];

    final streakSnapshot = user == null
        ? null
        : resolveHomeStreak(
            v2History: _ownedV2History(moodProvider, user.id),
            storedStreak: user.dayStreak,
            lastActivityDateKey: user.lastActivityDateKey,
            activeDateKeys: user.activeDateKeys,
            now: widget._nowProvider(),
          );
    final canViewRecap =
        MoodV2FeatureFlag.historyRead &&
        (moodProvider?.isMoodV2ReadEnabled ?? false);
    final backendActivityDates =
        streakSnapshot?.activeDateKeys
            .map(_dateFromActivityKey)
            .whereType<DateTime>()
            .toList(growable: false) ??
        const <DateTime>[];
    final activityDates = backendActivityDates.isNotEmpty
        ? backendActivityDates
        : moods.map((mood) => mood.createdAt).toList();
    // Profile setup stores the chosen nickname in the backwards-compatible
    // firstName field. Use it for the greeting rather than the registration
    // name, which may contain middle and last names.
    final displayName = user?.firstName?.trim();
    final role = user?.roleLabel;

    return base.copyWith(
      user: HomeUserData(
        displayName: (displayName == null || displayName.isEmpty)
            ? base.user.displayName
            : displayName,
        role: role ?? base.user.role,
        profilePhotoUrl: user?.profilePhotoUrl,
      ),
      assessment: user == null
          ? base.assessment
          : HomeAssessmentPromptData(
              title: switch (user.effectivePopulationRole) {
                PopulationRole.student => 'Check in on academic well-being',
                PopulationRole.teaching => 'Check in on teaching well-being',
                PopulationRole.nonTeaching =>
                  'Check in on workplace well-being',
                null => 'Complete your profile for a tailored assessment',
              },
              description:
                  user.verificationStatus == VerificationStatus.verified
                  ? 'Your questions are personalized for your verified ${user.roleLabel.toLowerCase()} role.'
                  : '${user.verificationStatus.label}. You can still use your declared role and all support services.',
              actionLabel: base.assessment.actionLabel,
              attemptsUsedThisMonth: base.assessment.attemptsUsedThisMonth,
              maxAttemptsPerMonth: base.assessment.maxAttemptsPerMonth,
              nextAvailableAt: base.assessment.nextAvailableAt,
              canTakeAssessment: base.assessment.canTakeAssessment,
            ),
      streak: user == null || streakSnapshot == null
          ? base.streak
          : HomeStreakData(
              title: 'Day streak',
              days: streakSnapshot.days,
              description: homeStreakDescription(
                streakSnapshot.state,
                days: streakSnapshot.days,
                canViewRecap: canViewRecap,
              ),
              linkLabel: '',
              lastActiveAt: user.lastActiveAt,
              state: streakSnapshot.state,
              canViewRecap: canViewRecap,
            ),
      days: activityDates.isEmpty
          ? base.days
          : HomeDashboardData.weekAround(
              widget._nowProvider(),
              activityDates: activityDates,
            ),
      mentalHealthCheck: latestReport == null
          ? base.mentalHealthCheck
          : HomeMentalHealthCheckData(
              title: latestReport.title,
              description: latestReport.hasEnoughData
                  ? 'Your weekly mental health summary is ready to review.'
                  : 'Your summary is ready and will become more detailed as you use MindMate.',
              durationLabel: latestReport.hasEnoughData
                  ? 'Updated this week'
                  : 'Ready for your data',
              actionLabel: 'View Summary',
            ),
    );
  }

  /// Mood V2 history for Home, only when it is enabled, loaded and belongs
  /// to the signed-in user (never a previous account's history).
  MoodHistoryWindow? _ownedV2History(MoodProvider? moodProvider, String uid) {
    if (!MoodV2FeatureFlag.homeRead || moodProvider == null) return null;
    if (!moodProvider.isMoodV2ReadEnabled || uid.isEmpty) return null;
    final history = moodProvider.v2History;
    if (history == null) return null;
    return history.events.every((event) => event.userId == uid)
        ? history
        : null;
  }

  void _openMoodJourney({int? milestoneDays}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MoodJourneyScreen(milestoneDays: milestoneDays),
      ),
    );
  }

  void _onStreakTap(HomeStreakData? streak) {
    final done =
        streak?.state == HomeStreakState.doneToday ||
        streak?.state == HomeStreakState.milestone;
    if (done && (streak?.canViewRecap ?? false)) {
      _openMoodJourney();
    } else {
      _openLogMood();
    }
  }

  DateTime? _dateFromActivityKey(String key) {
    final parts = key.split('-');
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) return null;
    return DateTime(year, month, day);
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

  HomeUserData _userFor(
    HomeDashboardData data,
    AssessmentProvider assessmentProvider,
  ) {
    final assessmentName = assessmentProvider.name.trim();
    final assessmentRole = assessmentProvider.selectedRole;

    return HomeUserData(
      displayName: assessmentName.isNotEmpty
          ? assessmentName
          : data.user.displayName.trim(),
      role: assessmentRole?.label ?? data.user.role,
      profilePhotoUrl: data.user.profilePhotoUrl,
    );
  }

  void _handleScroll() {}

  void _handleNavDestination(_HomeNavDestination destination) {
    switch (destination) {
      case _HomeNavDestination.today:
        _scrollToTop();
      case _HomeNavDestination.secretChat:
        Navigator.of(context).pushNamed(RouteNames.secretChat);
      case _HomeNavDestination.services:
        _openServices();
      case _HomeNavDestination.messages:
        Navigator.of(context).pushNamed(RouteNames.messages);
      case _HomeNavDestination.appointments:
        setState(() {
          _activeDestination = _HomeNavDestination.appointments;
          _showBottomNav = true;
          _appointmentBookingRequested = false;
        });
    }
  }

  void _scrollToTop() {
    setState(() {
      _activeDestination = _HomeNavDestination.today;
      _showBottomNav = true;
    });

    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: HomeMotion.duration(context, 420),
      curve: Curves.easeOutCubic,
    );
  }

  void _openProfile() {
    Navigator.of(context).pushNamed(RouteNames.profile);
  }

  void _openServices() {
    Navigator.of(context).pushNamed(RouteNames.services);
  }

  AppointmentModel? _nextAppointment(List<AppointmentModel> appointments) {
    final now = widget._nowProvider();
    final upcoming =
        appointments
            .where(
              (item) =>
                  {
                    AppointmentDisplayStatus.pending,
                    AppointmentDisplayStatus.requested,
                    AppointmentDisplayStatus.upcoming,
                    AppointmentDisplayStatus.confirmed,
                    AppointmentDisplayStatus.rescheduleProposed,
                  }.contains(appointmentDisplayStatus(item.status)) &&
                  !item.scheduledAt.isBefore(now),
            )
            .toList()
          ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return upcoming.isEmpty ? null : upcoming.first;
  }

  void _openAppointmentCalendar() {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HomeAppointmentCalendarScreen()));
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

  Future<void> _showAvailabilityDetails(
    PaccAvailabilityModel? availability,
    DateTime now,
  ) {
    final resolved = availability?.resolveScheduleAt(now);
    const weekdayNames = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
    ];
    String weeklySummary() {
      final weekdays = availability!.effectiveWeekdays;
      return [
        for (var d = 1; d <= 5; d++)
          '${weekdayNames[d - 1]}: ${weekdays[d]!.enabled ? '${formatPaccClock(weekdays[d]!.opensAt)} – ${formatPaccClock(weekdays[d]!.closesAt)}' : 'Closed'}',
      ].join('\n');
    }

    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('PACC office availability'),
        content: Text(
          availability == null
              ? 'The PACC schedule has not been published yet.'
              : 'Office status: ${resolved!.isOfficeOpen ? 'Open' : 'Closed'}\n'
                    '${formatPaccHoursLabel(resolved.schedule)}\n\n'
                    'Appointments: ${resolved.canBookAppointments ? 'Available' : 'Unavailable'}\n'
                    'Walk-ins: ${resolved.acceptsWalkIns ? 'Accepted' : 'Unavailable'}\n\n'
                    'Weekly office hours (PHT):\n${weeklySummary()}'
                    '${(resolved.closureReason ?? '').isNotEmpty ? '\n\n${resolved.closureReason}' : ''}',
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

  void _openAppointmentBooking() {
    setState(() {
      _activeDestination = _HomeNavDestination.appointments;
      _showBottomNav = true;
      _appointmentBookingRequested = true;
    });
  }

  Future<void> _openStudentAssessment() async {
    if (_isOpeningAssessment) return;
    _isOpeningAssessment = true;

    final userId = _currentUserId();
    try {
      if (userId != null && userId.isNotEmpty) {
        try {
          final eligibility = await context
              .read<AssessmentProvider>()
              .fullAssessmentEligibility(userId);
          if (!mounted) return;
          if (!eligibility.canStart) {
            await _showAssessmentLimitDialog(eligibility);
            return;
          }
        } catch (error, stackTrace) {
          debugPrint(
            'Full assessment eligibility check failed: $error\n$stackTrace',
          );
          if (!mounted) return;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text(
                  'Unable to verify assessment limit. You can continue for now.',
                ),
              ),
            );
        }
      }

      final shouldStart = await showDialog<bool>(
        context: context,
        builder: (context) {
          return AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: HomePalette.sun, width: 1.2),
            ),
            title: const Text(
              'Start Assessment?',
              style: TextStyle(
                color: HomePalette.text,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            content: const Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'This will open your role-based assessment questions (50 questions across five well-being areas on a four-point scale). You can skip questions while answering.',
                  style: TextStyle(
                    color: HomePalette.blueText,
                    fontSize: 13,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  'Disclaimer: This is a non-clinical well-being reflection calculated on our secure server using a fixed, published method — not a diagnosis or a mental-health test. Generative AI is not used to decide your result. If you are in distress, PACC is here to help.',
                  style: TextStyle(
                    color: HomePalette.text,
                    fontSize: 12,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                style: TextButton.styleFrom(
                  foregroundColor: HomePalette.orange,
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: HomePalette.sun,
                  foregroundColor: HomePalette.text,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                child: const Text('Start'),
              ),
            ],
          );
        },
      );

      if (shouldStart != true || !mounted) return;

      final assessmentProvider = context.read<AssessmentProvider>();
      final savedRole = context.read<UserProvider>().user?.assessmentRole;
      final role =
          savedRole ??
          assessmentProvider.selectedRole ??
          AssessmentRole.student;

      if (assessmentProvider.selectedRole != role) {
        assessmentProvider.selectRole(role);
      }

      Navigator.of(context).pushNamed(RouteNames.studentAssessment);
    } finally {
      _isOpeningAssessment = false;
    }
  }

  String? _currentUserId() {
    try {
      final authProvider = context.read<AuthProvider>();
      final authId = authProvider.userId ?? authProvider.hydrateCurrentUser();
      if (authId != null && authId.isNotEmpty) return authId;
    } on ProviderNotFoundException {
      // Tests and previews may provide only UserProvider.
    }
    final userId = context.read<UserProvider>().user?.id;
    return userId == null || userId.isEmpty ? null : userId;
  }

  Future<void> _showAssessmentLimitDialog(
    FullAssessmentEligibility eligibility,
  ) {
    final nextEligibleAt = eligibility.nextEligibleAt;
    final nextEligibleText = nextEligibleAt == null
        ? 'Please try again later.'
        : 'Try again on ${_formatEligibilityDate(nextEligibleAt)}.';

    return showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: HomePalette.sun, width: 1.2),
          ),
          title: const Text(
            'Assessment limit reached',
            style: TextStyle(
              color: HomePalette.text,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You can take the full assessment up to 2 times in 7 days, with 2 school days between attempts. $nextEligibleText',
                style: const TextStyle(
                  color: HomePalette.blueText,
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'School days are Monday to Friday, so weekends are not counted.',
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              style: FilledButton.styleFrom(
                backgroundColor: HomePalette.sun,
                foregroundColor: HomePalette.text,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text('Got it'),
            ),
          ],
        );
      },
    );
  }

  String _formatEligibilityDate(DateTime date) {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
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

    final local = date.toLocal();
    return '${weekdays[local.weekday - 1]}, ${months[local.month - 1]} ${local.day}, ${local.year}';
  }

  void _openResource(HomeResourceData resource) {
    if (resource.title == 'Talk to AI companion') {
      Navigator.of(context).pushNamed(RouteNames.mindAid);
      return;
    }

    Navigator.of(context).pushNamed(RouteNames.mentalHealthInsights);
  }

  void _openLogMood() {
    Navigator.of(context).pushNamed(RouteNames.logMood);
  }

  void _openPlaceholder(String title) {
    if (title == 'Log your mood' || title == 'Log Mood') {
      _openLogMood();
      return;
    }

    if (title == 'Mindful breathing' || title == 'Breathing exercise') {
      Navigator.of(context).pushNamed(RouteNames.mindfulBreathing);
      return;
    }

    if (title == 'Sleep Quality') {
      Navigator.of(context).pushNamed(RouteNames.sleepQuality);
      return;
    }

    if (title == 'Facial Recognition') {
      _openLogMood();
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => BlankHomeFeaturePage(title: title)),
    );
  }
}

class _HomeAppointmentPreview extends StatelessWidget {
  const _HomeAppointmentPreview({
    required this.appointment,
    required this.isLoading,
    required this.errorMessage,
    required this.onOpen,
    required this.onBook,
    required this.onRetry,
  });

  final AppointmentModel? appointment;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback onOpen;
  final VoidCallback onBook;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final item = appointment;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: HomeDecor.card(
        color: HomePalette.surfaceWarm,
        borderColor: const Color(0x80E8D38A),
        radius: HomeMetrics.radiusLarge,
      ),
      child: isLoading
          ? const Row(
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                SizedBox(width: 12),
                Text('Loading your appointments…', style: HomeTextStyles.body),
              ],
            )
          : errorMessage != null && item == null
          ? Row(
              children: [
                const Expanded(
                  child: Text(
                    'Unable to load appointments.',
                    style: HomeTextStyles.body,
                  ),
                ),
                TextButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            )
          : item == null
          ? Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: HomeCircleIconButton(
                    icon: Icons.calendar_today_outlined,
                    assetName: 'Calendar.png',
                    tooltip: 'Open appointment calendar',
                    onTap: onOpen,
                    size: 38,
                    iconSize: 20,
                  ),
                ),
                const Icon(
                  Icons.calendar_month_rounded,
                  size: 46,
                  color: HomePalette.muted,
                ),
                const SizedBox(height: 8),
                const Text(
                  'No upcoming appointments',
                  style: HomeTextStyles.bodyMuted,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: onBook,
                  style: FilledButton.styleFrom(
                    backgroundColor: HomePalette.sun,
                    foregroundColor: HomePalette.text,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  child: const Text('Appoint a Session'),
                ),
              ],
            )
          : InkWell(
              onTap: onOpen,
              borderRadius: BorderRadius.circular(HomeMetrics.radius),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 52,
                    decoration: BoxDecoration(
                      color: HomePalette.softGold,
                      borderRadius: BorderRadius.circular(HomeMetrics.radius),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${item.scheduledAt.day}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          _shortMonth(item.scheduledAt.month),
                          style: HomeTextStyles.caption,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Next appointment',
                          style: HomeTextStyles.cardTitle,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${item.scheduledTime} • ${item.location}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: HomeTextStyles.body,
                        ),
                        if ((item.counselorName ?? '').trim().isNotEmpty)
                          Text(
                            item.counselorName!.trim(),
                            style: HomeTextStyles.bodyMuted,
                          ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
    );
  }

  String _shortMonth(int month) => const [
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
}

class _HomeBottomNav extends StatelessWidget {
  const _HomeBottomNav({
    this.isVisible = true,
    required this.activeDestination,
    required this.onDestinationSelected,
  });

  final bool? isVisible;
  final _HomeNavDestination? activeDestination;
  final ValueChanged<_HomeNavDestination>? onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    final visible = isVisible ?? true;
    final active = activeDestination ?? _HomeNavDestination.today;
    final motionDuration = HomeMotion.duration(context, 220);

    return SafeArea(
      top: false,
      child: AnimatedSlide(
        offset: visible ? Offset.zero : const Offset(0, 1),
        duration: motionDuration,
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: HomeMotion.duration(context, 180),
          curve: Curves.easeOutCubic,
          child: IgnorePointer(
            ignoring: !visible,
            child: Container(
              height: 68,
              decoration: const BoxDecoration(
                color: HomePalette.surface,
                border: Border.fromBorderSide(
                  BorderSide(color: HomePalette.outlineStrong),
                ),
                borderRadius: BorderRadius.all(Radius.circular(22)),
                boxShadow: [
                  BoxShadow(
                    color: HomePalette.shadowStrong,
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _HomeBottomNavItem(
                    icon: Icons.home_outlined,
                    label: 'Home',
                    isActive: active == _HomeNavDestination.today,
                    onTap: () =>
                        onDestinationSelected?.call(_HomeNavDestination.today),
                  ),
                  _HomeBottomNavItem(
                    icon: PhosphorIcons.briefcase(PhosphorIconsStyle.regular),
                    label: 'Services',
                    isActive: active == _HomeNavDestination.services,
                    onTap: () => onDestinationSelected?.call(
                      _HomeNavDestination.services,
                    ),
                  ),
                  _HomeBottomNavItem(
                    icon: Icons.event_available_outlined,
                    label: 'Appointment',
                    isActive: active == _HomeNavDestination.appointments,
                    onTap: () => onDestinationSelected?.call(
                      _HomeNavDestination.appointments,
                    ),
                  ),
                  _HomeBottomNavItem(
                    icon: Icons.forum_outlined,
                    label: 'Forum',
                    isActive: active == _HomeNavDestination.secretChat,
                    onTap: () => onDestinationSelected?.call(
                      _HomeNavDestination.secretChat,
                    ),
                  ),
                  _HomeBottomNavItem(
                    icon: Icons.chat_bubble_outline,
                    label: 'Message',
                    isActive: active == _HomeNavDestination.messages,
                    onTap: () => onDestinationSelected?.call(
                      _HomeNavDestination.messages,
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

class _HomeBottomNavItem extends StatelessWidget {
  const _HomeBottomNavItem({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          width: double.infinity,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: HomeMotion.duration(context, 170),
                curve: Curves.easeOutCubic,
                width: isActive ? 36 : 30,
                height: isActive ? 34 : 30,
                decoration: BoxDecoration(
                  color: isActive
                      ? const Color(0xFFFFD75C)
                      : Colors.transparent,
                  border: isActive
                      ? Border.all(color: const Color(0x669A7000))
                      : null,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Center(
                      child: Icon(
                        icon,
                        size: 20,
                        color: label == 'Message'
                            ? const Color(0xFF111827)
                            : HomePalette.text,
                      ),
                    ),
                    if (label == 'Message')
                      const Positioned(
                        right: -7,
                        top: -7,
                        child: StudentCounselorUnreadBadge(),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    color: HomePalette.text,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

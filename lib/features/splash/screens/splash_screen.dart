import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/auth_provider.dart';
import '../../../providers/assessment_provider.dart';
import '../../../providers/user_provider.dart';
import '../../../routes/route_generator.dart';
import '../../../routes/route_names.dart';
import '../../authentication/auth_flow_routes.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _scaleAnimation;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _scaleAnimation = Tween<double>(
      begin: 0.9,
      end: 1,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

    _controller.forward();
    _openNextScreen();
  }

  void _navigateFromSplash(String routeName) {
    if (!mounted) return;
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    if (route == null || route.isCurrent) {
      navigator.pushReplacementNamed(routeName);
      return;
    }
    if (route.isActive) {
      final settings = RouteSettings(name: routeName);
      final newRoute =
          navigator.widget.onGenerateRoute?.call(settings) ??
          RouteGenerator.generateRoute(settings);
      navigator.replace<dynamic>(oldRoute: route, newRoute: newRoute);
    }
  }

  Future<void> _openNextScreen() async {
    await Future<void>.delayed(const Duration(milliseconds: 1900));
    if (!mounted) return;

    final authProvider = context.read<AuthProvider>();
    final userId = authProvider.hydrateCurrentUser();
    var routeName = RouteNames.login;
    if (userId != null && userId.isNotEmpty) {
      try {
        final userProvider = context.read<UserProvider>();
        final assessmentProvider = context.read<AssessmentProvider>();
        // A Student ID account that restarted mid-setup has no profile until
        // its email is verified and the setup is finished; the verification
        // screen resumes exactly that.
        final unfinishedStudentSetup = authProvider.currentUserIsStudentAlias;
        if (unfinishedStudentSetup && !authProvider.currentUserEmailVerified) {
          _navigateFromSplash(RouteNames.emailVerification);
          return;
        }
        final profileLoaded = await userProvider.loadProfile(userId);
        if (!mounted) return;
        if (authProvider.authenticatedUserId != userId) {
          _navigateFromSplash(RouteNames.login);
          return;
        }
        if (!profileLoaded || userProvider.user == null) {
          if (unfinishedStudentSetup) {
            _navigateFromSplash(RouteNames.emailVerification);
            return;
          }
          throw StateError('Your profile could not be loaded.');
        }
        final authEmail = authProvider.currentUserEmail;
        if (authEmail != null &&
            authEmail.isNotEmpty &&
            !authEmail.endsWith('@mindmate.local') &&
            !authProvider.currentUserEmailVerified) {
          routeName = RouteNames.emailVerification;
          _navigateFromSplash(routeName);
          return;
        }
        final gateRoute = gateRouteForUser(userProvider.user!);
        if (gateRoute != null) {
          routeName = gateRoute;
          _navigateFromSplash(routeName);
          return;
        }
        final completed = await assessmentProvider
            .ensureQuickAssessmentCompletion(userId);
        if (!mounted) return;
        if (authProvider.authenticatedUserId != userId) {
          _navigateFromSplash(RouteNames.login);
          return;
        }
        if (completed && userProvider.user?.quickAssessmentCompleted != true) {
          await userProvider.loadProfile(userId);
          if (!mounted) return;
          if (authProvider.authenticatedUserId != userId) {
            _navigateFromSplash(RouteNames.login);
            return;
          }
        }
        routeName = destinationAfterAuthentication(
          hasCompletedQuickAssessment: completed,
        );
      } catch (error) {
        debugPrint('Unable to verify assessment status on startup: $error');
        if (!mounted) return;
        if (authProvider.authenticatedUserId == userId) {
          await authProvider.signOut();
        }
      }
    }
    _navigateFromSplash(routeName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: _SplashColors.background,
      body: SafeArea(
        child: Stack(
          children: [
            _WarmGlow(alignment: Alignment.topLeft),
            _WarmGlow(alignment: Alignment.bottomRight),
            _SplashContent(),
          ],
        ),
      ),
    );
  }
}

class _SplashContent extends StatelessWidget {
  const _SplashContent();

  @override
  Widget build(BuildContext context) {
    final state = context.findAncestorStateOfType<_SplashScreenState>()!;
    final size = MediaQuery.sizeOf(context);
    final logoSize = size.width.clamp(0, 420) * 0.42;

    return Center(
      child: FadeTransition(
        opacity: state._fadeAnimation,
        child: SlideTransition(
          position: state._slideAnimation,
          child: ScaleTransition(
            scale: state._scaleAnimation,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: logoSize.clamp(132, 176).toDouble(),
                    height: logoSize.clamp(132, 176).toDouble(),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: _SplashColors.shadow.withAlpha(24),
                          blurRadius: 28,
                          offset: const Offset(0, 14),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/images/APP LOGO/MindMate_LOGO.jpg',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'MindMate',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _SplashColors.text,
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      height: 1,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'A softer space to check in with yourself.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _SplashColors.mutedText,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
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

class _WarmGlow extends StatelessWidget {
  const _WarmGlow({required this.alignment});

  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final isTop = alignment == Alignment.topLeft;

    return Align(
      alignment: alignment,
      child: Transform.translate(
        offset: Offset(isTop ? -80 : 70, isTop ? -70 : 80),
        child: Container(
          width: 220,
          height: 220,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: (isTop ? _SplashColors.warm : _SplashColors.softGreen)
                .withAlpha(58),
          ),
        ),
      ),
    );
  }
}

class _SplashColors {
  const _SplashColors._();

  static const background = Color(0xFFFFFCF4);
  static const warm = Color(0xFFFFC944);
  static const softGreen = Color(0xFFBFE3D6);
  static const text = Color(0xFF17201D);
  static const mutedText = Color(0xFF66736F);
  static const shadow = Color(0xFF4B3A12);
}

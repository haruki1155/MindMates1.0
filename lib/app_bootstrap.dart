import 'dart:async';

import 'package:flutter/material.dart';

import 'admin_main.dart';
import 'features/authentication/screens/student_set_password_page.dart';

Widget selectMindMateRoot({required bool isWeb, required Widget mobileApp}) {
  return isWeb ? const MindMateAdminApp() : mobileApp;
}

typedef AppInitializer = Future<void> Function();

class AppBootstrap extends StatefulWidget {
  const AppBootstrap({
    super.key,
    required this.initializer,
    required this.child,
    this.navigatorKey,
    this.timeout = const Duration(seconds: 45),
  });

  final AppInitializer initializer;
  final Widget child;
  final GlobalKey<NavigatorState>? navigatorKey;
  final Duration timeout;

  @override
  State<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<AppBootstrap>
    with WidgetsBindingObserver {
  Object? _error;
  var _ready = false;
  var _childFrameRendered = false;
  RouteInformation? _pendingRouteInformation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) {
    if (widget.navigatorKey == null) {
      return Future<bool>.value(false);
    }
    if (_ready && _childFrameRendered) {
      if (!StudentSetPasswordPage.supports(routeInformation.uri)) {
        return Future<bool>.value(false);
      }
      return Future<bool>.value(_deliverRoute(routeInformation.uri));
    }
    final routeName = routeInformation.uri.toString();
    if (routeName.isEmpty || routeName == '/') {
      return Future<bool>.value(true);
    }
    _pendingRouteInformation = routeInformation;
    return Future<bool>.value(true);
  }

  bool _deliverRoute(Uri uri) {
    final routeName = uri.toString();
    if (routeName.isEmpty || routeName == '/') return false;
    final navigator = widget.navigatorKey?.currentState;
    if (navigator == null) return false;

    String? topRouteName;
    navigator.popUntil((route) {
      topRouteName = route.settings.name;
      return true;
    });
    if (topRouteName == routeName) return true;
    final topUri = topRouteName == null ? null : Uri.tryParse(topRouteName!);
    if (topUri != null &&
        StudentSetPasswordPage.supports(topUri) &&
        StudentSetPasswordPage.supports(uri)) {
      final topId =
          StudentSetPasswordPage.queryParameter(topUri, 'id')?.trim() ?? '';
      final nextId =
          StudentSetPasswordPage.queryParameter(uri, 'id')?.trim() ?? '';
      if (topId == nextId) return true;
      navigator.pushReplacementNamed(routeName);
      return true;
    }
    navigator.pushNamed(routeName);
    return true;
  }

  void _replayPendingRoute() {
    final pending = _pendingRouteInformation;
    if (pending == null) return;
    _pendingRouteInformation = null;
    _deliverRoute(pending.uri);
  }

  Future<void> _initialize() async {
    setState(() {
      _ready = false;
      _childFrameRendered = false;
      _error = null;
    });
    try {
      await widget.initializer().timeout(widget.timeout);
      if (mounted) {
        setState(() => _ready = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_ready) return;
          _childFrameRendered = true;
          _replayPendingRoute();
        });
      }
    } catch (error, stackTrace) {
      debugPrint('MindMate bootstrap failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return widget.child;
    if (_error != null) {
      return _StartupFailure(error: _error!, onRetry: _initialize);
    }
    return const _StartupLoading();
  }
}

class _StartupLoading extends StatelessWidget {
  const _StartupLoading();

  static const _scaffold = Scaffold(
    backgroundColor: Color(0xFFFFFCF4),
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 20),
          Text('Starting MindMate…'),
        ],
      ),
    ),
  );

  Route<void> _buildRoute(RouteSettings settings) =>
      MaterialPageRoute<void>(settings: settings, builder: (_) => _scaffold);

  @override
  Widget build(BuildContext context) => MaterialApp(
    onGenerateInitialRoutes: (initialRoute) => [
      _buildRoute(RouteSettings(name: initialRoute)),
    ],
    onGenerateRoute: _buildRoute,
  );
}

class _StartupFailure extends StatelessWidget {
  const _StartupFailure({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  Widget _buildScaffold(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFFFFCF4),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 48),
            const SizedBox(height: 16),
            const Text(
              'MindMate could not start',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'Check your connection and app configuration, then try again.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              'Startup code: ${_codeFor(error)}',
              style: const TextStyle(fontFamily: 'monospace'),
            ),
            const SizedBox(height: 20),
            ElevatedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    ),
  );

  Route<void> _buildRoute(RouteSettings settings) =>
      MaterialPageRoute<void>(settings: settings, builder: _buildScaffold);

  @override
  Widget build(BuildContext context) => MaterialApp(
    onGenerateInitialRoutes: (initialRoute) => [
      _buildRoute(RouteSettings(name: initialRoute)),
    ],
    onGenerateRoute: _buildRoute,
  );

  static String _codeFor(Object error) {
    if (error is TimeoutException) return 'startup-timeout';
    final value = RegExp(
      r'\b[a-z]+(?:-[a-z]+)+\b',
    ).firstMatch(error.toString())?.group(0);
    return value ?? 'startup-failed';
  }
}

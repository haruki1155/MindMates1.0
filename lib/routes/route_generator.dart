import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../features/authentication/auth_flow_routes.dart';
import '../features/authentication/screens/student_set_password_page.dart';
import '../providers/auth_provider.dart';
import '../providers/user_provider.dart';
import 'app_pages.dart';
import 'route_names.dart';

class RouteGenerator {
  const RouteGenerator._();

  static List<Route<dynamic>> generateInitialRoutes(String initialRouteName) {
    final uri = Uri.tryParse(initialRouteName);
    if (uri != null && StudentSetPasswordPage.supports(uri)) {
      return [
        generateRoute(const RouteSettings(name: RouteNames.login)),
        generateRoute(RouteSettings(name: initialRouteName)),
      ];
    }
    return [generateRoute(const RouteSettings(name: RouteNames.splash))];
  }

  static Route<dynamic> generateRoute(RouteSettings settings) {
    final builder = AppPages.routes[settings.name];

    if (builder != null) {
      return MaterialPageRoute(builder: builder, settings: settings);
    }

    final name = settings.name;
    if (name != null && name.isNotEmpty) {
      final uri = Uri.tryParse(name);
      if (uri != null && StudentSetPasswordPage.supports(uri)) {
        return MaterialPageRoute(
          builder: (_) => StudentSetPasswordPage(
            initialStudentId: StudentSetPasswordPage.queryParameter(uri, 'id'),
            onPasswordSet: completeMobileStudentPasswordSet,
          ),
          settings: settings,
        );
      }
    }

    return MaterialPageRoute(
      builder: (_) =>
          const Scaffold(body: Center(child: Text('Page not found'))),
      settings: settings,
    );
  }

  @visibleForTesting
  static Future<void> completeMobileStudentPasswordSet(
    BuildContext context,
    String studentId,
    String newPassword,
  ) async {
    final authProvider = context.read<AuthProvider>();
    final userProvider = context.read<UserProvider>();
    final navigator = Navigator.of(context);

    try {
      await authProvider.signOut();
    } catch (error) {
      debugPrint(
        'Failed to clear prior session before student sign-in: $error',
      );
    }
    userProvider.setUser(null);
    if (!context.mounted) return;

    final userId = await authProvider.signInWithStudentId(
      studentId: studentId,
      password: newPassword,
    );
    if (!context.mounted) return;
    if (userId == null ||
        !await userProvider.loadProfile(userId) ||
        userProvider.user == null) {
      try {
        await authProvider.signOut();
      } catch (_) {}
      userProvider.setUser(null);
      if (!context.mounted) return;
      navigator.pushNamedAndRemoveUntil(RouteNames.login, (route) => false);
      return;
    }
    if (!context.mounted) return;
    final next = gateRouteForUser(userProvider.user!) ?? RouteNames.splash;
    navigator.pushNamedAndRemoveUntil(next, (route) => false);
  }
}

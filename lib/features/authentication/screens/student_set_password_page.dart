import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/config/app_environment.dart';
import '../../../core/platform/browser_navigation.dart';
import '../../../repositories/auth_repository.dart';
import '../../../repositories/student_roster_repository.dart';
import 'student_change_password_screen.dart';

typedef StudentSignIn = Future<void> Function(String email, String password);
typedef StudentPasswordSetCallback =
    Future<void> Function(
      BuildContext context,
      String studentId,
      String newPassword,
    );
typedef IsolatedFirebaseAppLoader = Future<FirebaseApp> Function();

const _isolatedAppName = 'student-set-password';
Future<FirebaseApp>? _isolatedAppFuture;

final RegExp _androidMobileUserAgentPattern = RegExp(
  r'Android.*Mobile|Mobile.*Android',
  caseSensitive: false,
);

/// Returns true only for Android mobile phone browsers. Desktop browsers,
/// Android tablets, and iPhone/iPad browsers stay on the web form by default.
bool isAndroidMobileBrowser(String userAgent) =>
    _androidMobileUserAgentPattern.hasMatch(userAgent);

/// Builds an Android `intent://` URI targeting the MindMate app's
/// `/student/set-password` deep link, with a fragment-free `S.browser_fallback_url`
/// carrying `web=1` so uninstalled devices fall back to the browser form
/// without a redirect loop.
String buildAndroidSetPasswordIntentUri({
  required Uri webUri,
  required String androidPackageName,
  String? studentId,
}) {
  final explicitId = studentId?.trim() ?? '';
  final resolvedStudentId = explicitId.isNotEmpty
      ? explicitId
      : (StudentSetPasswordPage.queryParameter(webUri, 'id')?.trim() ?? '');
  final query = resolvedStudentId.isEmpty
      ? ''
      : '?id=${Uri.encodeQueryComponent(resolvedStudentId)}';
  final buffer = StringBuffer(
    'intent://open${StudentSetPasswordPage.path}$query#Intent;scheme=mindmate;',
  );
  final trimmedPackage = androidPackageName.trim();
  if (trimmedPackage.isNotEmpty) {
    buffer.write('package=${Uri.encodeComponent(trimmedPackage)};');
  }
  final scheme = webUri.scheme.toLowerCase();
  if ((scheme == 'http' || scheme == 'https') && webUri.host.isNotEmpty) {
    final cleanWebUri = webUri.removeFragment();
    final fallbackQuery = <String, String>{
      ...StudentSetPasswordPage.safeQueryParameters(cleanWebUri),
      'web': '1',
    };
    if (resolvedStudentId.isNotEmpty) {
      fallbackQuery['id'] = resolvedStudentId;
    } else {
      fallbackQuery.remove('id');
    }
    final fallbackUri = cleanWebUri.replace(queryParameters: fallbackQuery);
    buffer.write(
      'S.browser_fallback_url=${Uri.encodeComponent(fallbackUri.toString())};',
    );
  }
  buffer.write('end');
  return buffer.toString();
}

/// A second Firebase app with its own, unsaved auth session, so a student
/// using this page never signs out (or replaces) a staff session in the same
/// browser.
@visibleForTesting
Future<FirebaseApp> loadIsolatedStudentSetPasswordApp({
  IsolatedFirebaseAppLoader? loader,
}) {
  final existing = _isolatedAppFuture;
  if (existing != null) return existing;
  late final Future<FirebaseApp> future;
  future = Future<FirebaseApp>.microtask(() async {
    try {
      if (loader != null) return await loader();
      FirebaseApp? app;
      for (final candidate in Firebase.apps) {
        if (candidate.name == _isolatedAppName) {
          app = candidate;
          break;
        }
      }
      if (app == null) {
        try {
          app = await Firebase.initializeApp(
            name: _isolatedAppName,
            options: Firebase.app().options,
          );
        } on FirebaseException catch (error) {
          if (error.code != 'duplicate-app') rethrow;
          app = Firebase.app(_isolatedAppName);
        }
      }
      if (kIsWeb) {
        await FirebaseAuth.instanceFor(
          app: app,
        ).setPersistence(Persistence.NONE);
      }
      return app;
    } catch (_) {
      if (identical(_isolatedAppFuture, future)) {
        _isolatedAppFuture = null;
      }
      rethrow;
    }
  });
  _isolatedAppFuture = future;
  return future;
}

@visibleForTesting
void resetIsolatedStudentSetPasswordAppForTesting() {
  _isolatedAppFuture = null;
}

Future<FirebaseApp> _isolatedApp() => loadIsolatedStudentSetPasswordApp();

/// Set-password page linked from the emailed student login: the student proves
/// the temporary password and sets a permanent one. On Android mobile phone
/// browsers this first offers a 1-tap hand-off into the MindMate mobile app;
/// desktop browsers and in-app launches go straight to the form.
class StudentSetPasswordPage extends StatefulWidget {
  const StudentSetPasswordPage({
    super.key,
    this.initialStudentId,
    this.webUri,
    this.repository,
    this.signIn,
    this.signOut,
    this.onPasswordSet,
    this.onOpenExternalUrl,
    this.isWebOverride,
    this.userAgentOverride,
    this.androidPackageNameOverride,
  });

  static const path = '/student/set-password';

  static bool supports(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    final validScheme = switch (scheme) {
      '' => !uri.hasAuthority,
      'http' || 'https' => uri.host.isNotEmpty,
      'mindmate' => uri.host.toLowerCase() == 'open',
      _ => false,
    };
    if (!validScheme) return false;
    final normalizedPath = uri.path.replaceFirst(RegExp(r'/+$'), '');
    return normalizedPath == path;
  }

  /// Decodes query parameters one entry at a time so an invalid UTF-8
  /// percent-escape in any query entry never crashes deep-link or web routing.
  static Map<String, String> safeQueryParameters(Uri uri) {
    if (!uri.hasQuery || uri.query.isEmpty) return const <String, String>{};
    final result = <String, String>{};
    for (final segment in uri.query.split('&')) {
      if (segment.isEmpty) continue;
      final index = segment.indexOf('=');
      try {
        if (index == -1) {
          result[Uri.decodeQueryComponent(segment)] = '';
        } else if (index != 0) {
          final key = Uri.decodeQueryComponent(segment.substring(0, index));
          final value = Uri.decodeQueryComponent(segment.substring(index + 1));
          result[key] = value;
        }
      } on FormatException {
        // Skip malformed percent-encoded query entry.
      } on ArgumentError {
        // Skip malformed percent-encoded query entry.
      }
    }
    return result;
  }

  static String? queryParameter(Uri uri, String name) =>
      safeQueryParameters(uri)[name];

  final String? initialStudentId;
  final Uri? webUri;
  final StudentRosterRepository? repository;
  final StudentSignIn? signIn;
  final Future<void> Function()? signOut;
  final StudentPasswordSetCallback? onPasswordSet;
  final void Function(String url)? onOpenExternalUrl;
  final bool? isWebOverride;
  final String? userAgentOverride;
  final String? androidPackageNameOverride;

  @override
  State<StudentSetPasswordPage> createState() => _StudentSetPasswordPageState();
}

class _StudentSetPasswordPageState extends State<StudentSetPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  late final _studentId = TextEditingController(
    text: _resolveInitialStudentId(),
  );

  String _resolveInitialStudentId() {
    final explicit = widget.initialStudentId?.trim() ?? '';
    if (explicit.isNotEmpty) return explicit;
    final webUri = widget.webUri;
    if (webUri == null) return '';
    return StudentSetPasswordPage.queryParameter(webUri, 'id')?.trim() ?? '';
  }
  final _temporary = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _saving = false;
  bool _done = false;
  bool _obscure = true;
  bool _useWebForm = false;
  String? _error;

  bool get _hasPrefilledId => _studentId.text.isNotEmpty;
  bool get _isWeb => widget.isWebOverride ?? kIsWeb;
  Uri get _effectiveWebUri => widget.webUri ?? Uri.base;
  String get _effectiveUserAgent =>
      widget.userAgentOverride ?? browserUserAgent();
  String get _effectiveAndroidPackageName =>
      widget.androidPackageNameOverride ??
      AppEnvironmentConfig.expectedAndroidPackageName;
  bool get _webBypassRequested =>
      StudentSetPasswordPage.queryParameter(_effectiveWebUri, 'web')?.trim() ==
      '1';
  bool get _shouldShowMobileAppHandoff =>
      !_useWebForm &&
      !_done &&
      _isWeb &&
      !_webBypassRequested &&
      isAndroidMobileBrowser(_effectiveUserAgent);

  @override
  void dispose() {
    _studentId.dispose();
    _temporary.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _openInAndroidApp() {
    final studentId = _studentId.text.trim();
    final intentUri = buildAndroidSetPasswordIntentUri(
      webUri: _effectiveWebUri,
      androidPackageName: _effectiveAndroidPackageName,
      studentId: studentId.isNotEmpty ? studentId : widget.initialStudentId,
    );
    (widget.onOpenExternalUrl ?? assignBrowserLocation)(intentUri);
  }

  Future<void> _signIn(String email, String password) async {
    final signIn = widget.signIn;
    if (signIn != null) return signIn(email, password);
    await FirebaseAuth.instanceFor(
      app: await _isolatedApp(),
    ).signInWithEmailAndPassword(email: email, password: password);
  }

  Future<void> _signOut() async {
    final signOut = widget.signOut;
    if (signOut != null) return signOut();
    await FirebaseAuth.instanceFor(app: await _isolatedApp()).signOut();
  }

  Future<StudentRosterRepository> _repository() async =>
      widget.repository ??
      StudentRosterRepository(
        functions: FirebaseFunctions.instanceFor(
          app: await _isolatedApp(),
          region: AppEnvironmentConfig.functionsRegion,
        ),
      );

  String _messageFor(Object error) {
    if (error is FirebaseAuthException) {
      return switch (error.code) {
        'too-many-requests' =>
          'Too many attempts. Wait a few minutes, then try again.',
        'network-request-failed' =>
          'No internet connection. Check it and try again.',
        _ => 'Student ID or temporary password is incorrect.',
      };
    }
    if (error is FirebaseFunctionsException) {
      final details = error.details;
      final reason = details is Map ? details['reason'] : null;
      if (reason == 'expired' ||
          reason == 'not-pending' ||
          reason == 'weak-password') {
        return error.message ?? 'Choose a different password.';
      }
      if (error.code == 'unavailable') {
        return 'No internet connection. Check it and try again.';
      }
    }
    return 'We could not set your password. Please try again.';
  }

  Future<void> _submit() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final studentId = _studentId.text.trim();
    final newPassword = _password.text;
    setState(() {
      _saving = true;
      _error = null;
    });
    String? error;
    try {
      // Copy-paste from an email often brings spaces; generated IDs and
      // temporary passwords never contain them.
      await _signIn(
        AuthRepository.studentAuthAliasEmail(studentId),
        _temporary.text.trim(),
      );
      await (await _repository()).completePasswordChange(newPassword);
    } catch (e) {
      error = _messageFor(e);
    } finally {
      await _signOut().catchError((_) {});
    }
    if (!mounted) return;
    if (error == null && widget.onPasswordSet != null) {
      try {
        await widget.onPasswordSet!(context, studentId, newPassword);
      } catch (e, stackTrace) {
        debugPrint('Post-password-set navigation failed: $e');
        debugPrintStack(stackTrace: stackTrace);
      }
      if (!mounted) return;
      setState(() {
        _saving = false;
        _done = true;
      });
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
      _done = error == null;
    });
  }

  Widget _mobileAppHandoff(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(
          Icons.phone_android_outlined,
          size: 56,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(height: 16),
        Text(
          'Open MindMate to set your password',
          style: theme.textTheme.headlineSmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        const Text(
          'Continue in the MindMate mobile app to change your temporary '
          'password and sign in to your account.',
          textAlign: TextAlign.center,
        ),
        if (_hasPrefilledId) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Student ID: ${_studentId.text}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _openInAndroidApp,
          child: const Text('Open MindMate app'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => setState(() => _useWebForm = true),
          child: const Text('Continue in browser instead'),
        ),
        const SizedBox(height: 12),
        Text(
          'If MindMate is not installed on this phone yet, you can still set '
          'your password right here in your browser.',
          style: theme.textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool secret = true,
    bool autofocus = false,
    String? helper,
    Iterable<String>? autofill,
    TextInputAction action = TextInputAction.next,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      enabled: !_saving,
      autofocus: autofocus,
      obscureText: secret && _obscure,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: autofill,
      textInputAction: action,
      onFieldSubmitted: action == TextInputAction.done
          ? (_) => _submit()
          : null,
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperMaxLines: 2,
      ),
      validator:
          validator ??
          (value) => (value ?? '').trim().isEmpty ? 'Required.' : null,
    ),
  );

  Widget _success(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Icon(
          Icons.check_circle_outline,
          size: 56,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(height: 12),
        Text('Password set', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text(
          'Password set. Sign in to the MindMate app with your '
          'Student ID and new password.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'You can close this page.',
          style: theme.textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _form(BuildContext context) {
    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text(
                'Enter the Student ID and temporary password from your '
                'email, then choose your own password.',
              ),
            ),
            _field(
              _studentId,
              'Student ID',
              secret: false,
              autofocus: !_hasPrefilledId,
              autofill: const [AutofillHints.username],
            ),
            _field(
              _temporary,
              'Temporary password',
              autofocus: _hasPrefilledId,
              autofill: const [AutofillHints.password],
            ),
            _field(
              _password,
              'New password',
              helper:
                  'At least 10 characters, with upper- and lower-case '
                  'letters and a number.',
              autofill: const [AutofillHints.newPassword],
              validator: validateStudentPermanentPassword,
            ),
            _field(
              _confirmation,
              'Confirm new password',
              autofill: const [AutofillHints.newPassword],
              action: TextInputAction.done,
              validator: (value) =>
                  value != _password.text ? 'Passwords do not match.' : null,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Tooltip(
                message: _obscure ? 'Show passwords' : 'Hide passwords',
                child: TextButton.icon(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  label: Text(_obscure ? 'Show passwords' : 'Hide passwords'),
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Set password'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Set your MindMate password')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: _done
                  ? _success(context)
                  : _shouldShowMobileAppHandoff
                  ? _mobileAppHandoff(context)
                  : _form(context),
            ),
          ),
        ),
      ),
    );
  }
}

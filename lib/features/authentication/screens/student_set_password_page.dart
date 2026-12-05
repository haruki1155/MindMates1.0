import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../repositories/auth_repository.dart';
import '../../../repositories/student_roster_repository.dart';
import 'student_change_password_screen.dart';

typedef StudentSignIn = Future<void> Function(String email, String password);

const _isolatedAppName = 'student-set-password';
Future<FirebaseApp>? _isolatedAppFuture;

/// A second Firebase app with its own, unsaved auth session, so a student
/// using this page never signs out (or replaces) a staff session in the same
/// browser.
Future<FirebaseApp> _isolatedApp() => _isolatedAppFuture ??= () async {
  for (final app in Firebase.apps) {
    if (app.name == _isolatedAppName) return app;
  }
  final app = await Firebase.initializeApp(
    name: _isolatedAppName,
    options: Firebase.app().options,
  );
  if (kIsWeb) {
    await FirebaseAuth.instanceFor(app: app).setPersistence(Persistence.NONE);
  }
  return app;
}();

/// Web page linked from the emailed student login: the student proves the
/// temporary password and sets a permanent one. The server
/// (`completeStudentPasswordChange`) enforces every rule; this page always
/// signs out afterwards so no student session is kept.
class StudentSetPasswordPage extends StatefulWidget {
  const StudentSetPasswordPage({
    super.key,
    this.initialStudentId,
    this.repository,
    this.signIn,
    this.signOut,
  });

  static const path = '/student/set-password';

  static bool supports(Uri uri) => uri.path == path;

  final String? initialStudentId;
  final StudentRosterRepository? repository;
  final StudentSignIn? signIn;
  final Future<void> Function()? signOut;

  @override
  State<StudentSetPasswordPage> createState() => _StudentSetPasswordPageState();
}

class _StudentSetPasswordPageState extends State<StudentSetPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  late final _studentId = TextEditingController(
    text: widget.initialStudentId?.trim() ?? '',
  );
  final _temporary = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _saving = false;
  bool _done = false;
  bool _obscure = true;
  String? _error;

  bool get _hasPrefilledId => _studentId.text.isNotEmpty;

  @override
  void dispose() {
    _studentId.dispose();
    _temporary.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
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
          region: 'us-central1',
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
    setState(() {
      _saving = true;
      _error = null;
    });
    String? error;
    try {
      // Copy-paste from an email often brings spaces; generated IDs and
      // temporary passwords never contain them.
      await _signIn(
        AuthRepository.studentAuthAliasEmail(_studentId.text.trim()),
        _temporary.text.trim(),
      );
      await (await _repository()).completePasswordChange(_password.text);
    } catch (e) {
      error = _messageFor(e);
    } finally {
      await _signOut().catchError((_) {});
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
      _done = error == null;
    });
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
              child: _done ? _success(context) : _form(context),
            ),
          ),
        ),
      ),
    );
  }
}

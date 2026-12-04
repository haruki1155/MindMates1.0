import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../repositories/auth_repository.dart';
import '../../../repositories/student_roster_repository.dart';
import 'student_change_password_screen.dart';

typedef StudentSignIn = Future<void> Function(String email, String password);

/// Web page linked from the emailed student login: the student proves the
/// temporary password and sets a permanent one. The server
/// (`completeStudentPasswordChange`) enforces every rule; this page always
/// signs out afterwards so the portal never keeps a student session.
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
    text: widget.initialStudentId ?? '',
  );
  final _temporary = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _saving = false;
  bool _done = false;
  String? _error;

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
    await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  Future<void> _signOut() =>
      (widget.signOut ?? FirebaseAuth.instance.signOut)();

  String _messageFor(Object error) {
    if (error is FirebaseAuthException) {
      return 'Student ID or temporary password is incorrect.';
    }
    if (error is FirebaseFunctionsException) {
      final details = error.details;
      final reason = details is Map ? details['reason'] : null;
      if (reason == 'expired' ||
          reason == 'not-pending' ||
          reason == 'weak-password') {
        return error.message ?? 'Choose a different password.';
      }
    }
    return 'We could not set your password. Please try again.';
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    String? error;
    try {
      await _signIn(
        AuthRepository.studentAuthAliasEmail(_studentId.text),
        _temporary.text,
      );
      await (widget.repository ?? StudentRosterRepository())
          .completePasswordChange(_password.text);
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
    bool obscure = true,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      obscureText: obscure,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(labelText: label),
      validator:
          validator ??
          (value) => (value ?? '').trim().isEmpty ? 'Required.' : null,
    ),
  );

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
                  ? const Text(
                      'Password set. Sign in to the MindMate app with your '
                      'Student ID and new password.',
                    )
                  : Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(bottom: 16),
                            child: Text(
                              'Enter the Student ID and temporary password '
                              'from your email, then choose your own password.',
                            ),
                          ),
                          _field(_studentId, 'Student ID', obscure: false),
                          _field(_temporary, 'Temporary password'),
                          _field(
                            _password,
                            'New password',
                            validator: validateStudentPermanentPassword,
                          ),
                          _field(
                            _confirmation,
                            'Confirm new password',
                            validator: (value) => value != _password.text
                                ? 'Passwords do not match.'
                                : null,
                          ),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                _error!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          FilledButton(
                            onPressed: _saving ? null : _submit,
                            child: _saving
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Set password'),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

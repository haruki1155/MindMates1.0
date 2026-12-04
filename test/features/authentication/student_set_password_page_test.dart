import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/admin_main.dart';
import 'package:mind_mates/features/authentication/screens/student_set_password_page.dart';
import 'package:mind_mates/repositories/student_roster_repository.dart';

class _Repo extends StudentRosterRepository {
  final changes = <String>[];
  Object? error;

  @override
  Future<void> completePasswordChange(String newPassword) async {
    if (error != null) throw error!;
    changes.add(newPassword);
  }
}

class _Session {
  final events = <String>[];
  Object? signInError;

  Future<void> signIn(String email, String password) async {
    events.add('signIn $email $password');
    if (signInError != null) throw signInError!;
  }

  Future<void> signOut() async => events.add('signOut');
}

Future<void> _pump(
  WidgetTester tester, {
  required _Repo repo,
  required _Session session,
  String? id,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: StudentSetPasswordPage(
        initialStudentId: id,
        repository: repo,
        signIn: session.signIn,
        signOut: session.signOut,
      ),
    ),
  );
}

Future<void> _fill(
  WidgetTester tester, {
  String id = '2021-00123',
  String temp = 'TempPass1234',
  String next = 'NewPassword1',
  String confirm = 'NewPassword1',
}) async {
  await tester.enterText(find.widgetWithText(TextFormField, 'Student ID'), id);
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Temporary password'),
    temp,
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'New password'),
    next,
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Confirm new password'),
    confirm,
  );
  await tester.tap(find.widgetWithText(FilledButton, 'Set password'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the four fields and prefills Student ID from ?id=', (
    tester,
  ) async {
    await _pump(tester, repo: _Repo(), session: _Session(), id: '2021-00123');
    for (final label in [
      'Student ID',
      'Temporary password',
      'New password',
      'Confirm new password',
    ]) {
      expect(find.widgetWithText(TextFormField, label), findsOneWidget);
    }
    expect(find.text('2021-00123'), findsOneWidget);
  });

  testWidgets('blocks submit when new and confirm differ', (tester) async {
    final repo = _Repo();
    final session = _Session();
    await _pump(tester, repo: repo, session: session);
    await _fill(tester, confirm: 'Different123');
    expect(find.text('Passwords do not match.'), findsOneWidget);
    expect(session.events, isEmpty);
    expect(repo.changes, isEmpty);
  });

  testWidgets('blocks a weak new password before calling the server', (
    tester,
  ) async {
    final session = _Session();
    await _pump(tester, repo: _Repo(), session: session);
    await _fill(tester, next: 'short', confirm: 'short');
    expect(find.text('Use at least 10 characters.'), findsOneWidget);
    expect(session.events, isEmpty);
  });

  testWidgets(
    'success signs in with the alias, sets the password, then signs out',
    (tester) async {
      final repo = _Repo();
      final session = _Session();
      await _pump(tester, repo: repo, session: session);
      await _fill(tester);
      expect(session.events, [
        'signIn 202100123@students.mindmate.local TempPass1234',
        'signOut',
      ]);
      expect(repo.changes, ['NewPassword1']);
      expect(
        find.text(
          'Password set. Sign in to the MindMate app with your Student ID '
          'and new password.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('a wrong temporary password says so and never calls the server', (
    tester,
  ) async {
    final repo = _Repo();
    final session = _Session()
      ..signInError = FirebaseAuthException(code: 'invalid-credential');
    await _pump(tester, repo: repo, session: session);
    await _fill(tester);
    expect(
      find.text('Student ID or temporary password is incorrect.'),
      findsOneWidget,
    );
    expect(repo.changes, isEmpty);
    expect(session.events.last, 'signOut');
  });

  testWidgets('an expired temporary password shows the server message', (
    tester,
  ) async {
    final repo = _Repo()
      ..error = FirebaseFunctionsException(
        code: 'failed-precondition',
        message: 'This temporary password has expired. Ask for a new login.',
        details: {'reason': 'expired'},
      );
    final session = _Session();
    await _pump(tester, repo: repo, session: session);
    await _fill(tester);
    expect(
      find.text('This temporary password has expired. Ask for a new login.'),
      findsOneWidget,
    );
    expect(session.events.last, 'signOut');
  });

  testWidgets(
    'trims pasted spaces around the Student ID and temporary password',
    (tester) async {
      final repo = _Repo();
      final session = _Session();
      await _pump(tester, repo: repo, session: session);
      await _fill(tester, id: '  2021-00123 ', temp: ' TempPass1234	');
      expect(
        session.events.first,
        'signIn 202100123@students.mindmate.local TempPass1234',
      );
      expect(repo.changes, ['NewPassword1']);
    },
  );

  testWidgets('shows the password rules before the student types', (
    tester,
  ) async {
    await _pump(tester, repo: _Repo(), session: _Session());
    expect(
      find.text(
        'At least 10 characters, with upper- and lower-case letters and a number.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('the eye button reveals and hides the passwords', (tester) async {
    await _pump(tester, repo: _Repo(), session: _Session());
    bool obscured() => tester
        .widget<EditableText>(
          find.descendant(
            of: find.widgetWithText(TextFormField, 'New password'),
            matching: find.byType(EditableText),
          ),
        )
        .obscureText;
    expect(obscured(), isTrue);
    await tester.tap(find.byTooltip('Show passwords'));
    await tester.pump();
    expect(obscured(), isFalse);
    await tester.tap(find.byTooltip('Hide passwords'));
    await tester.pump();
    expect(obscured(), isTrue);
  });

  testWidgets('pressing Enter on the confirm field submits the form', (
    tester,
  ) async {
    final repo = _Repo();
    await _pump(tester, repo: repo, session: _Session(), id: '2021-00123');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Temporary password'),
      'TempPass1234',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'New password'),
      'NewPassword1',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm new password'),
      'NewPassword1',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(repo.changes, ['NewPassword1']);
  });

  testWidgets('too many attempts gets its own message', (tester) async {
    final session = _Session()
      ..signInError = FirebaseAuthException(code: 'too-many-requests');
    await _pump(tester, repo: _Repo(), session: session);
    await _fill(tester);
    expect(
      find.text('Too many attempts. Wait a few minutes, then try again.'),
      findsOneWidget,
    );
  });

  testWidgets('no connection gets its own message', (tester) async {
    final session = _Session()
      ..signInError = FirebaseAuthException(code: 'network-request-failed');
    await _pump(tester, repo: _Repo(), session: session);
    await _fill(tester);
    expect(
      find.text('No internet connection. Check it and try again.'),
      findsOneWidget,
    );
  });

  testWidgets('success screen tells the student what to do next', (
    tester,
  ) async {
    await _pump(tester, repo: _Repo(), session: _Session());
    await _fill(tester);
    expect(find.text('Password set'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('MindMateAdminApp routes /student/set-password to the page', (
    tester,
  ) async {
    await tester.pumpWidget(
      MindMateAdminApp(
        initialUri: Uri.parse(
          'https://portal.example/student/set-password?id=2021-00123',
        ),
        authGateBuilder: (_) => const Scaffold(body: Text('Sign In Gate')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(StudentSetPasswordPage), findsOneWidget);
    expect(find.text('Sign In Gate'), findsNothing);
    expect(find.text('2021-00123'), findsOneWidget);
  });
}

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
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

  group('mobile app hand-off and URI resolution', () {
    const desktopChromeUa =
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';
    const androidPhoneChromeUa =
        'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/126.0.6478.122 Mobile Safari/537.36';
    const androidTabletChromeUa =
        'Mozilla/5.0 (Linux; Android 14; SM-X910) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/126.0.6478.122 Safari/537.36';
    const iphoneSafariUa =
        'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) '
        'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 '
        'Mobile/15E148 Safari/604.1';
    const ipadSafariUa =
        'Mozilla/5.0 (iPad; CPU OS 17_5 like Mac OS X) '
        'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 '
        'Mobile/15E148 Safari/604.1';

    test(
      'supports normalizes optional trailing slash and validates scheme',
      () {
        expect(
          StudentSetPasswordPage.supports(Uri.parse('/student/set-password')),
          isTrue,
        );
        expect(
          StudentSetPasswordPage.supports(Uri.parse('/student/set-password/')),
          isTrue,
        );
        expect(
          StudentSetPasswordPage.supports(
            Uri.parse('https://paaccmindmate.com/student/set-password?id=123'),
          ),
          isTrue,
        );
        expect(
          StudentSetPasswordPage.supports(
            Uri.parse('mindmate://open/student/set-password?id=123'),
          ),
          isTrue,
        );
        expect(
          StudentSetPasswordPage.supports(
            Uri.parse('mindmate://open/student/set-password/?id=123'),
          ),
          isTrue,
        );
        expect(
          StudentSetPasswordPage.supports(
            Uri.parse('mindmate://other/student/set-password?id=123'),
          ),
          isFalse,
        );
        expect(
          StudentSetPasswordPage.supports(
            Uri.parse('javascript://open/student/set-password'),
          ),
          isFalse,
        );
        expect(
          StudentSetPasswordPage.supports(
            Uri.parse('file:///student/set-password'),
          ),
          isFalse,
        );
        expect(
          StudentSetPasswordPage.supports(
            Uri.parse('//evil.example/student/set-password'),
          ),
          isFalse,
        );
        expect(
          StudentSetPasswordPage.supports(
            Uri.parse('http:///student/set-password'),
          ),
          isFalse,
        );
        expect(
          StudentSetPasswordPage.supports(
            Uri.parse('https:///student/set-password'),
          ),
          isFalse,
        );
        expect(
          StudentSetPasswordPage.supports(
            Uri.parse('/student/set-password/extra'),
          ),
          isFalse,
        );
        expect(StudentSetPasswordPage.supports(Uri.parse('/')), isFalse);
      },
    );

    test('isAndroidMobileBrowser matches Android phones only', () {
      expect(isAndroidMobileBrowser(androidPhoneChromeUa), isTrue);
      expect(
        isAndroidMobileBrowser(
          'Mozilla/5.0 (Android 14; Mobile; rv:127.0) Gecko/127.0 Firefox/127.0',
        ),
        isTrue,
      );
      expect(isAndroidMobileBrowser('Custom Mobile Browser Android'), isTrue);

      expect(isAndroidMobileBrowser(desktopChromeUa), isFalse);
      expect(isAndroidMobileBrowser(androidTabletChromeUa), isFalse);
      expect(isAndroidMobileBrowser(iphoneSafariUa), isFalse);
      expect(isAndroidMobileBrowser(ipadSafariUa), isFalse);
      expect(isAndroidMobileBrowser(''), isFalse);
    });

    test(
      'buildAndroidSetPasswordIntentUri encodes package and fragment-free fallback',
      () {
        final intentUri = buildAndroidSetPasswordIntentUri(
          webUri: Uri.parse(
            'https://paaccmindmate.com/student/set-password?id=2021-00123#/',
          ),
          androidPackageName: 'com.example.mind_mates.staging',
          studentId: '2021-00123',
        );
        expect(
          intentUri,
          'intent://open/student/set-password?id=2021-00123#Intent;'
          'scheme=mindmate;'
          'package=com.example.mind_mates.staging;'
          'S.browser_fallback_url='
          '${Uri.encodeComponent('https://paaccmindmate.com/student/set-password?id=2021-00123&web=1')};'
          'end',
        );

        final withoutId = buildAndroidSetPasswordIntentUri(
          webUri: Uri.parse('https://paaccmindmate.com/student/set-password#/'),
          androidPackageName: 'ph.edu.ucu.mindmates',
        );
        expect(
          withoutId,
          'intent://open/student/set-password#Intent;'
          'scheme=mindmate;'
          'package=ph.edu.ucu.mindmates;'
          'S.browser_fallback_url='
          '${Uri.encodeComponent('https://paaccmindmate.com/student/set-password?web=1')};'
          'end',
        );

        final nonHttpFallback = buildAndroidSetPasswordIntentUri(
          webUri: Uri.parse('file:///student/set-password'),
          androidPackageName: 'ph.edu.ucu.mindmates',
          studentId: '2021-00123',
        );
        expect(
          nonHttpFallback,
          'intent://open/student/set-password?id=2021-00123#Intent;'
          'scheme=mindmate;'
          'package=ph.edu.ucu.mindmates;'
          'end',
        );

        final blankStudentIdFallback = buildAndroidSetPasswordIntentUri(
          webUri: Uri.parse(
            'https://paaccmindmate.com/student/set-password?id=%202021-00123%20',
          ),
          androidPackageName: 'ph.edu.ucu.mindmates',
          studentId: '   ',
        );
        expect(
          blankStudentIdFallback,
          'intent://open/student/set-password?id=2021-00123#Intent;'
          'scheme=mindmate;'
          'package=ph.edu.ucu.mindmates;'
          'S.browser_fallback_url='
          '${Uri.encodeComponent('https://paaccmindmate.com/student/set-password?id=2021-00123&web=1')};'
          'end',
        );

        final emptyQueryIdReplaced = buildAndroidSetPasswordIntentUri(
          webUri: Uri.parse(
            'https://paaccmindmate.com/student/set-password?id=',
          ),
          androidPackageName: 'ph.edu.ucu.mindmates',
          studentId: '2021-00123',
        );
        expect(
          emptyQueryIdReplaced,
          'intent://open/student/set-password?id=2021-00123#Intent;'
          'scheme=mindmate;'
          'package=ph.edu.ucu.mindmates;'
          'S.browser_fallback_url='
          '${Uri.encodeComponent('https://paaccmindmate.com/student/set-password?id=2021-00123&web=1')};'
          'end',
        );

        final whitespaceOnlyIdStripped = buildAndroidSetPasswordIntentUri(
          webUri: Uri.parse(
            'https://paaccmindmate.com/student/set-password?id=%20%20',
          ),
          androidPackageName: 'ph.edu.ucu.mindmates',
        );
        expect(
          whitespaceOnlyIdStripped,
          'intent://open/student/set-password#Intent;'
          'scheme=mindmate;'
          'package=ph.edu.ucu.mindmates;'
          'S.browser_fallback_url='
          '${Uri.encodeComponent('https://paaccmindmate.com/student/set-password?web=1')};'
          'end',
        );

        final malformedParamIgnored = buildAndroidSetPasswordIntentUri(
          webUri: Uri.parse(
            'https://paaccmindmate.com/student/set-password?id=2021-00123&bad=%FF',
          ),
          androidPackageName: 'ph.edu.ucu.mindmates',
        );
        expect(
          malformedParamIgnored,
          'intent://open/student/set-password?id=2021-00123#Intent;'
          'scheme=mindmate;'
          'package=ph.edu.ucu.mindmates;'
          'S.browser_fallback_url='
          '${Uri.encodeComponent('https://paaccmindmate.com/student/set-password?id=2021-00123&web=1')};'
          'end',
        );
      },
    );

    testWidgets('desktop web renders default 4-field form directly', (
      tester,
    ) async {
      final launched = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: StudentSetPasswordPage(
            initialStudentId: '2021-00123',
            webUri: Uri.parse(
              'https://paaccmindmate.com/student/set-password?id=2021-00123',
            ),
            isWebOverride: true,
            userAgentOverride: desktopChromeUa,
            onOpenExternalUrl: launched.add,
            repository: _Repo(),
            signIn: _Session().signIn,
            signOut: _Session().signOut,
          ),
        ),
      );
      expect(
        find.widgetWithText(FilledButton, 'Open MindMate app'),
        findsNothing,
      );
      expect(find.widgetWithText(TextFormField, 'Student ID'), findsOneWidget);
      expect(
        find.widgetWithText(TextFormField, 'Temporary password'),
        findsOneWidget,
      );
      expect(launched, isEmpty);
    });

    testWidgets('Android tablet and iOS Safari stay on the default web form', (
      tester,
    ) async {
      for (final ua in [androidTabletChromeUa, iphoneSafariUa, ipadSafariUa]) {
        await tester.pumpWidget(
          MaterialApp(
            home: StudentSetPasswordPage(
              initialStudentId: '2021-00123',
              webUri: Uri.parse(
                'https://paaccmindmate.com/student/set-password?id=2021-00123',
              ),
              isWebOverride: true,
              userAgentOverride: ua,
              repository: _Repo(),
              signIn: _Session().signIn,
              signOut: _Session().signOut,
            ),
          ),
        );
        expect(
          find.widgetWithText(FilledButton, 'Open MindMate app'),
          findsNothing,
        );
        expect(
          find.widgetWithText(TextFormField, 'Student ID'),
          findsOneWidget,
        );
      }
    });

    testWidgets(
      'Android phone on web shows hand-off card, launches intent on tap, and falls back in browser',
      (tester) async {
        final launched = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            home: StudentSetPasswordPage(
              initialStudentId: '2021-00123',
              webUri: Uri.parse(
                'https://paaccmindmate.com/student/set-password?id=2021-00123#/',
              ),
              isWebOverride: true,
              userAgentOverride: androidPhoneChromeUa,
              androidPackageNameOverride: 'com.example.mind_mates.staging',
              onOpenExternalUrl: launched.add,
              repository: _Repo(),
              signIn: _Session().signIn,
              signOut: _Session().signOut,
            ),
          ),
        );

        expect(find.text('Open MindMate to set your password'), findsOneWidget);
        expect(find.text('Student ID: 2021-00123'), findsOneWidget);
        expect(find.byType(TextFormField), findsNothing);
        expect(launched, isEmpty);

        await tester.tap(
          find.widgetWithText(FilledButton, 'Open MindMate app'),
        );
        await tester.pump();
        expect(launched, [
          'intent://open/student/set-password?id=2021-00123#Intent;'
              'scheme=mindmate;'
              'package=com.example.mind_mates.staging;'
              'S.browser_fallback_url='
              '${Uri.encodeComponent('https://paaccmindmate.com/student/set-password?id=2021-00123&web=1')};'
              'end',
        ]);

        await tester.tap(
          find.widgetWithText(OutlinedButton, 'Continue in browser instead'),
        );
        await tester.pumpAndSettle();
        expect(
          find.widgetWithText(TextFormField, 'Student ID'),
          findsOneWidget,
        );
        expect(find.text('2021-00123'), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, 'Open MindMate app'),
          findsNothing,
        );
      },
    );

    testWidgets('?web=1 bypasses Android hand-off card straight to web form', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: StudentSetPasswordPage(
            initialStudentId: '2021-00123',
            webUri: Uri.parse(
              'https://paaccmindmate.com/student/set-password?id=2021-00123&web=1',
            ),
            isWebOverride: true,
            userAgentOverride: androidPhoneChromeUa,
            repository: _Repo(),
            signIn: _Session().signIn,
            signOut: _Session().signOut,
          ),
        ),
      );

      expect(
        find.widgetWithText(FilledButton, 'Open MindMate app'),
        findsNothing,
      );
      expect(find.widgetWithText(TextFormField, 'Student ID'), findsOneWidget);
      expect(find.text('2021-00123'), findsOneWidget);
    });

    testWidgets(
      'onPasswordSet runs after isolated sign-out and only on password-change success',
      (tester) async {
        final events = <String>[];
        final repo = _Repo();
        final session = _Session();
        await tester.pumpWidget(
          MaterialApp(
            home: StudentSetPasswordPage(
              initialStudentId: '2021-00123',
              repository: repo,
              signIn: (email, password) async {
                events.add('isolated-signIn');
                await session.signIn(email, password);
              },
              signOut: () async {
                events.add('isolated-signOut');
                await session.signOut();
              },
              onPasswordSet: (context, studentId, newPassword) async {
                events.add('onPasswordSet $studentId $newPassword');
              },
            ),
          ),
        );

        await _fill(tester, id: '  2021-00123  ');
        expect(events, [
          'isolated-signIn',
          'isolated-signOut',
          'onPasswordSet 2021-00123 NewPassword1',
        ]);
      },
    );

    test('MindMateAdminApp.resolveActionUri resolves /student/set-password', () {
      final resolved = MindMateAdminApp.resolveActionUri(
        '/student/set-password?id=2021-00123',
        Uri.parse(
          'https://paaccmindmate.com/?stale=1#/student/set-password?id=2021-00123',
        ),
      );
      expect(
        resolved.toString(),
        'https://paaccmindmate.com/student/set-password?id=2021-00123',
      );
      expect(resolved.hasFragment, isFalse);

      final resolvedNoQuery = MindMateAdminApp.resolveActionUri(
        '/student/set-password',
        Uri.parse('https://paaccmindmate.com/?stale=1'),
      );
      expect(
        resolvedNoQuery.toString(),
        'https://paaccmindmate.com/student/set-password',
      );
    });

    testWidgets(
      'MindMateAdminApp resolves defaultRouteNameTestValue for /student/set-password and passes webUri',
      (tester) async {
        tester.binding.platformDispatcher.defaultRouteNameTestValue =
            '/student/set-password?id=2021-00123&web=1';
        addTearDown(
          tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
        );

        await tester.pumpWidget(
          MindMateAdminApp(
            authGateBuilder: (_) => const Scaffold(body: Text('Sign In Gate')),
          ),
        );
        await tester.pumpAndSettle();

        final page = tester.widget<StudentSetPasswordPage>(
          find.byType(StudentSetPasswordPage),
        );
        expect(page.initialStudentId, '2021-00123');
        expect(page.webUri?.path, '/student/set-password');
        expect(page.webUri?.queryParameters['web'], '1');
      },
    );

    testWidgets(
      'prefills Student ID from webUri when initialStudentId is omitted',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: StudentSetPasswordPage(
              webUri: Uri.parse(
                'https://paaccmindmate.com/student/set-password?id=2021-00987',
              ),
              isWebOverride: true,
              userAgentOverride: androidPhoneChromeUa,
              repository: _Repo(),
              signIn: _Session().signIn,
              signOut: _Session().signOut,
            ),
          ),
        );

        expect(find.text('Student ID: 2021-00987'), findsOneWidget);
        await tester.tap(
          find.widgetWithText(OutlinedButton, 'Continue in browser instead'),
        );
        await tester.pumpAndSettle();
        expect(find.text('2021-00987'), findsOneWidget);
      },
    );

    testWidgets(
      'MindMateAdminApp and StudentSetPasswordPage handle malformed percent-encoded query params without throwing',
      (tester) async {
        await tester.pumpWidget(
          MindMateAdminApp(
            initialUri: Uri.parse(
              'https://paaccmindmate.com/student/set-password?id=2021-00123&bad=%FF&web=1',
            ),
            authGateBuilder: (_) => const Scaffold(body: Text('Sign In Gate')),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(StudentSetPasswordPage), findsOneWidget);
        expect(find.text('2021-00123'), findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            home: StudentSetPasswordPage(
              webUri: Uri.parse(
                'https://paaccmindmate.com/student/set-password?id=%FF&web=1',
              ),
              isWebOverride: true,
              userAgentOverride: androidPhoneChromeUa,
              repository: _Repo(),
              signIn: _Session().signIn,
              signOut: _Session().signOut,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.widgetWithText(FilledButton, 'Open MindMate app'),
          findsNothing,
        );
        expect(
          find.widgetWithText(TextFormField, 'Student ID'),
          findsOneWidget,
        );
      },
    );

    test(
      'loadIsolatedStudentSetPasswordApp clears cache on both sync and async errors and retries cleanly',
      () async {
        resetIsolatedStudentSetPasswordAppForTesting();
        addTearDown(resetIsolatedStudentSetPasswordAppForTesting);

        // Synchronous throw before any await must not throw LateInitializationError
        // or leave a permanently failed future cached.
        await expectLater(
          loadIsolatedStudentSetPasswordApp(
            loader: () => throw StateError('sync-init-failed'),
          ),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'sync-init-failed',
            ),
          ),
        );

        // Async failure must also clear the cached future.
        await expectLater(
          loadIsolatedStudentSetPasswordApp(
            loader: () async {
              await Future<void>.delayed(Duration.zero);
              throw StateError('async-init-failed');
            },
          ),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'async-init-failed',
            ),
          ),
        );

        // Subsequent retry succeeds and caches the resolved app.
        final app = _FakeFirebaseApp();
        var calls = 0;
        final first = await loadIsolatedStudentSetPasswordApp(
          loader: () async {
            calls++;
            return app;
          },
        );
        final second = await loadIsolatedStudentSetPasswordApp(
          loader: () async {
            calls++;
            return _FakeFirebaseApp();
          },
        );
        expect(identical(first, app), isTrue);
        expect(identical(second, app), isTrue);
        expect(calls, 1);
      },
    );
  });
}

class _FakeFirebaseApp extends Fake implements FirebaseApp {}

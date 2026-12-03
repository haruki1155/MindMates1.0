import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/authentication/screens/signup_screen.dart';
import 'package:mind_mates/features/quick_assessment/models/quick_assessment_models.dart';
import 'package:mind_mates/models/user_model.dart';
import 'package:mind_mates/providers/assessment_provider.dart';
import 'package:mind_mates/providers/auth_provider.dart';
import 'package:mind_mates/providers/user_provider.dart';
import 'package:mind_mates/repositories/assessment_repository.dart';
import 'package:mind_mates/repositories/auth_repository.dart';
import 'package:mind_mates/repositories/user_repository.dart';
import 'package:mind_mates/routes/route_names.dart';
import 'package:mind_mates/services/auth/auth_service.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('signup opens directly on the employee form with Employee No.', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_SignupHarness(authProvider: _FakeAuthProvider()));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Email Address'), findsWidgets);
    expect(find.byKey(const Key('signup-email-guide')), findsNothing);
    expect(find.text('Employee registration'), findsNothing);
    expect(find.textContaining('JOT1234'), findsNothing);
    expect(find.textContaining('7 characters'), findsNothing);
    expect(find.textContaining('3 letters'), findsNothing);
    expect(find.text('Student? Email me my login'), findsOneWidget);
    expect(find.text('Employee No.'), findsWidgets);
    expect(find.text('Employee ID'), findsNothing);
    expect(find.text('Student account'), findsNothing);
    expect(find.text('Student ID'), findsNothing);
    expect(find.text('Course or Program'), findsNothing);
    expect(find.text('Year Level'), findsNothing);
  });

  testWidgets(
    'department dropdown includes academic colleges and Non-Teaching',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _SignupHarness(authProvider: _FakeAuthProvider()),
      );
      await _settleSignup(tester);

      expect(find.text('College or Department'), findsWidgets);
      expect(find.text('Course or Program'), findsNothing);

      await _selectDropdownItem(
        tester,
        fieldLabel: 'College or Department',
        itemLabel: 'Non-Teaching',
      );
      expect(find.text('Non-Teaching'), findsOneWidget);
      // College or Department stays visible after selecting Non-Teaching.
      expect(find.text('College or Department'), findsWidgets);
      expect(find.text('Sector'), findsNothing);
    },
  );

  testWidgets('signup requires College or Department', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final authProvider = _FakeAuthProvider();
    await tester.pumpWidget(_SignupHarness(authProvider: authProvider));
    await _settleSignup(tester);

    await _fillRequiredTextFields(tester);
    await _acceptTerms(tester);

    await tester.tap(find.text('Sign Up'));
    await tester.pump();

    expect(find.text('College or department is required'), findsOneWidget);
    expect(authProvider.signupCalls, 0);
  });

  testWidgets('invalid Employee No. format is rejected and does not submit', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final authProvider = _FakeAuthProvider();
    await tester.pumpWidget(_SignupHarness(authProvider: authProvider));
    await _settleSignup(tester);

    await _fillRequiredTextFields(tester, employeeNo: 'EMP-1001');
    await _selectDropdownItem(
      tester,
      fieldLabel: 'College or Department',
      itemLabel: 'College of Nursing',
    );
    await _acceptTerms(tester);

    for (final invalid in [
      'EMP-1001',
      'JO1234',
      'JOT12345',
      '1234JOT',
      '20260001',
    ]) {
      await tester.enterText(
        find.byKey(const Key('signup-employee-no')),
        invalid,
      );
      await tester.tap(find.text('Sign Up'));
      await tester.pump();

      expect(
        find.text('Enter a valid Employee No.'),
        findsOneWidget,
        reason: invalid,
      );
      expect(find.textContaining('e.g.'), findsNothing, reason: invalid);
      expect(find.textContaining('7-character'), findsNothing, reason: invalid);
      expect(find.textContaining('3 letters'), findsNothing, reason: invalid);
      expect(authProvider.signupCalls, 0, reason: invalid);
    }
  });

  testWidgets(
    'any valid email with an academic college registers a Teaching employee and normalizes Employee No.',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final authProvider = _FakeAuthProvider();
      await tester.pumpWidget(_SignupHarness(authProvider: authProvider));
      await _settleSignup(tester);

      await _fillRequiredTextFields(
        tester,
        email: 'teacher.personal@gmail.com',
        employeeNo: 'jot1234',
      );
      await _selectDropdownItem(
        tester,
        fieldLabel: 'College or Department',
        itemLabel: 'College of Nursing',
      );
      await _acceptTerms(tester);

      await tester.tap(find.text('Sign Up'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining('Teaching employee'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Confirm & Continue'));
      await tester.pumpAndSettle();

      expect(authProvider.signupCalls, 1);
      expect(authProvider.role, AssessmentRole.faculty);
      expect(authProvider.employeeId, 'JOT1234');
      expect(authProvider.department, 'College of Nursing');
      expect(authProvider.sector, isNull);
      expect(authProvider.course, '');
      expect(find.text('onboarding target'), findsOneWidget);
    },
  );

  testWidgets(
    'selecting Non-Teaching on College or Department registers a Non-Teaching employee',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final authProvider = _FakeAuthProvider();
      await tester.pumpWidget(_SignupHarness(authProvider: authProvider));
      await _settleSignup(tester);

      await _fillRequiredTextFields(
        tester,
        email: 'staff.member@yahoo.com',
        employeeNo: 'ABC5678',
      );
      await _selectDropdownItem(
        tester,
        fieldLabel: 'College or Department',
        itemLabel: 'Non-Teaching',
      );
      await _acceptTerms(tester);

      await tester.tap(find.text('Sign Up'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining('Non-Teaching employee'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Confirm & Continue'));
      await tester.pumpAndSettle();

      expect(authProvider.signupCalls, 1);
      expect(authProvider.role, AssessmentRole.staff);
      expect(authProvider.employeeId, 'ABC5678');
      expect(authProvider.department, 'Non-Teaching');
      expect(authProvider.sector, 'Non-Teaching');
      expect(find.text('onboarding target'), findsOneWidget);
    },
  );

  testWidgets(
    'Google employee profile setup accepts personal Gmail with valid Employee No. and Non-Teaching',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final authProvider = _FakeAuthProvider(googleEmail: 'employee@gmail.com');
      await tester.pumpWidget(_SignupHarness(authProvider: authProvider));
      await _settleSignup(tester);

      expect(
        tester
            .widget<TextFormField>(
              find.widgetWithText(TextFormField, 'Email Address'),
            )
            .controller
            ?.text,
        'employee@gmail.com',
      );
      // Google setup has no password fields.
      expect(find.text('Password'), findsNothing);

      await _fillRequiredTextFields(
        tester,
        includeEmail: false,
        includePassword: false,
        employeeNo: 'jot9876',
      );
      await _selectDropdownItem(
        tester,
        fieldLabel: 'College or Department',
        itemLabel: 'Non-Teaching',
      );
      await _acceptTerms(tester);

      await tester.tap(find.text('Sign Up'));
      await tester.pumpAndSettle();

      expect(authProvider.googleProfileCalls, 1);
      expect(authProvider.role, AssessmentRole.staff);
      expect(authProvider.employeeId, 'JOT9876');
      expect(authProvider.department, 'Non-Teaching');
      expect(authProvider.sector, 'Non-Teaching');
    },
  );

  testWidgets('student link on sign up points to student activation', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_SignupHarness(authProvider: _FakeAuthProvider()));
    await _settleSignup(tester);

    await tester.ensureVisible(find.text('Student? Email me my login'));
    await tester.tap(find.text('Student? Email me my login'));
    await tester.pumpAndSettle();
    expect(find.text('login request target'), findsOneWidget);
  });

  testWidgets('a Google profile setup can always get back to sign in', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final authProvider = _FakeAuthProvider(googleEmail: 'leo@gmail.com');
    await tester.pumpWidget(_SignupHarness(authProvider: authProvider));
    await _settleSignup(tester);

    final back = find.text('Back to sign in');
    await tester.ensureVisible(back);
    await tester.tap(back);
    await tester.pumpAndSettle();

    expect(authProvider.signOutCalls, 1);
    expect(find.text('login target'), findsOneWidget);
  });

  testWidgets(
    'student activation from a Google profile setup keeps login reachable',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final authProvider = _FakeAuthProvider(googleEmail: 'leo@gmail.com');
      await tester.pumpWidget(_SignupHarness(authProvider: authProvider));
      await _settleSignup(tester);

      await tester.ensureVisible(find.text('Student? Email me my login'));
      await tester.tap(find.text('Student? Email me my login'));
      await tester.pumpAndSettle();

      expect(authProvider.signOutCalls, 1);
      expect(find.text('login request target'), findsOneWidget);

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('login target'), findsOneWidget);
    },
  );

  testWidgets('the password signup path also offers a way back to sign in', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final authProvider = _FakeAuthProvider();
    await tester.pumpWidget(_SignupHarness(authProvider: authProvider));
    await _settleSignup(tester);

    final back = find.text('Back to sign in');
    await tester.ensureVisible(back);
    await tester.tap(back);
    await tester.pumpAndSettle();

    expect(authProvider.signOutCalls, 0);
    expect(find.text('login target'), findsOneWidget);
  });
}

Future<void> _fillRequiredTextFields(
  WidgetTester tester, {
  String email = 'leo@gmail.com',
  String employeeNo = 'JOT1234',
  bool includeEmail = true,
  bool includePassword = true,
}) async {
  await tester.tap(find.text('Select date'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('15').last);
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
  if (includeEmail) {
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email Address'),
      email,
    );
  }
  await tester.enterText(
    find.widgetWithText(TextFormField, 'First Name'),
    'Leo',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Last Name'),
    'Molar',
  );
  await tester.enterText(
    find.byKey(const Key('signup-employee-no')),
    employeeNo,
  );
  await _selectDropdownItem(
    tester,
    fieldLabel: 'Sex / Gender',
    itemLabel: 'Prefer not to say',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Position or Designation'),
    'Coordinator',
  );
  if (includePassword) {
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'password123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm Password'),
      'password123',
    );
  }
  await tester.pump();
}

Future<void> _settleSignup(WidgetTester tester) async {
  await tester.pumpAndSettle();
  expect(find.text('Before you create an account'), findsNothing);
  expect(find.byType(AlertDialog), findsNothing);
}

Future<void> _acceptTerms(WidgetTester tester) async {
  final termsControl = find.byKey(const Key('registration-terms-control'));
  await tester.ensureVisible(termsControl);
  await tester.tap(termsControl);
  await tester.pumpAndSettle();

  final agreeButton = find.byKey(const Key('terms-agree'));
  expect(tester.widget<FilledButton>(agreeButton).onPressed, isNull);
  await tester.drag(
    find.byKey(const Key('terms-scroll-view')),
    const Offset(0, -2000),
  );
  await tester.pumpAndSettle();
  expect(tester.widget<FilledButton>(agreeButton).onPressed, isNotNull);
  await tester.tap(agreeButton);
  await tester.pumpAndSettle();

  expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
}

Future<void> _selectDropdownItem(
  WidgetTester tester, {
  required String fieldLabel,
  required String itemLabel,
}) async {
  final field = find.byWidgetPredicate(
    (widget) =>
        widget is DropdownButtonFormField<String> &&
        widget.decoration.hintText == fieldLabel,
  );
  await tester.ensureVisible(field);
  await tester.tap(field);
  await tester.pumpAndSettle();

  final item = find.text(itemLabel).last;
  await tester.ensureVisible(item);
  await tester.tap(item);
  await tester.pumpAndSettle();
}

class _SignupHarness extends StatelessWidget {
  const _SignupHarness({required this.authProvider});

  final AuthProvider authProvider;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
        ChangeNotifierProvider<UserProvider>(
          create: (_) => UserProvider(_FakeUserRepository()),
        ),
        ChangeNotifierProvider<AssessmentProvider>(
          create: (_) => AssessmentProvider(_FakeAssessmentRepository()),
        ),
      ],
      child: MaterialApp(
        home: const SignupScreen(),
        routes: {
          RouteNames.studentLoginRequest: (_) =>
              const Scaffold(body: Center(child: Text('login request target'))),
          RouteNames.onboarding: (_) =>
              const Scaffold(body: Center(child: Text('onboarding target'))),
          RouteNames.profileSetup: (_) =>
              const Scaffold(body: Center(child: Text('profile setup target'))),
          RouteNames.emailVerification: (_) =>
              const Scaffold(body: Center(child: Text('verification target'))),
          RouteNames.login: (_) =>
              const Scaffold(body: Center(child: Text('login target'))),
        },
      ),
    );
  }
}

class _FakeAuthProvider extends AuthProvider {
  _FakeAuthProvider({this.googleEmail}) : super(_FakeAuthRepository());

  final String? googleEmail;
  int signOutCalls = 0;
  int signupCalls = 0;
  int googleProfileCalls = 0;
  String? department;
  String? course;
  String? sector;
  String? employeeId;
  String? yearLevel;
  String? position;
  String? schoolId;
  AssessmentRole? role;
  String? gender;

  @override
  String? get currentUserEmail => googleEmail;

  @override
  bool get currentUserEmailVerified => googleEmail != null;

  @override
  String? get currentUserDisplayName => null;

  @override
  Future<void> signOut() async {
    signOutCalls += 1;
  }

  @override
  Future<String?> completeGoogleProfile({
    required String firstName,
    required String lastName,
    required String schoolId,
    required String department,
    required String course,
    required String yearLevel,
    required DateTime dateOfBirth,
    String? middleName,
    String? sector,
    String? employeeId,
    String? position,
    AssessmentRole role = AssessmentRole.faculty,
    String? gender,
  }) async {
    googleProfileCalls += 1;
    this.department = department;
    this.course = course;
    this.sector = sector;
    this.employeeId = employeeId;
    this.yearLevel = yearLevel;
    this.position = position;
    this.schoolId = schoolId;
    this.role = role;
    this.gender = gender;
    return 'google_user_1';
  }

  @override
  Future<String?> signUp({
    required String password,
    required String firstName,
    required String lastName,
    required String schoolId,
    required String department,
    required String course,
    String? sector,
    String? employeeId,
    String? yearLevel,
    String? position,
    String? middleName,
    AssessmentRole? role,
    DateTime? dateOfBirth,
    String? gender,
  }) async {
    signupCalls += 1;
    this.department = department;
    this.course = course;
    this.sector = sector;
    this.employeeId = employeeId;
    this.yearLevel = yearLevel;
    this.position = position;
    this.schoolId = schoolId;
    this.role = role;
    this.gender = gender;
    return 'user_1';
  }
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository() : super(AuthService());
}

class _FakeUserRepository extends UserRepository {
  @override
  Future<UserModel?> fetchUserProfile(String uid) async {
    return UserModel(id: uid, email: 'leo@example.com');
  }
}

class _FakeAssessmentRepository extends AssessmentRepository {}

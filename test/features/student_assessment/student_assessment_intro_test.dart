import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/quick_assessment/models/quick_assessment_models.dart';
import 'package:mind_mates/features/student_assessment/screens/student_assessment_screen.dart';
import 'package:mind_mates/features/student_assessment/models/student_assessment_models.dart';
import 'package:mind_mates/models/profile_roles.dart';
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
  testWidgets('legacy intro omits V4-only claims', (tester) async {
    final assessment = AssessmentProvider(AssessmentRepository());
    if (assessment.isV4FullAssessment) return;
    await tester.pumpWidget(_app(assessment));
    await tester.pump();
    expect(find.textContaining('50-question'), findsNothing);
    expect(find.textContaining('secure server'), findsNothing);
    expect(find.textContaining('simple agreement scale'), findsOneWidget);
  });

  testWidgets(
    'fresh entry waits for acknowledgement before creating a session',
    (tester) async {
      final assessment = AssessmentProvider(AssessmentRepository());
      await tester.pumpWidget(_app(assessment));
      await tester.pump();
      expect(find.text('Before you start'), findsOneWidget);
      expect(assessment.hasStudentAssessmentStarted, isFalse);
      if (assessment.isV4FullAssessment) {
        expect(
          find.text(
            'This is a 50-question reflection across five well-being areas.',
          ),
          findsOneWidget,
        );
      }
      await tester.ensureVisible(find.text('I understand, start assessment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I understand, start assessment'));
      await tester.pump();
      expect(assessment.hasStudentAssessmentStarted, isTrue);
      expect(find.text('Before you start'), findsNothing);
    },
  );

  testWidgets('same-user session resumes without disclaimer or reset', (
    tester,
  ) async {
    final assessment = AssessmentProvider(AssessmentRepository());
    assessment.startStudentAssessment(userId: 'student-1');
    final originalSession = assessment.v4SubmissionId;
    await tester.pumpWidget(_app(assessment));
    await tester.pump();
    expect(find.text('Before you start'), findsNothing);
    expect(assessment.v4SubmissionId, originalSession);
  });

  testWidgets('saved session requires a new acknowledgement and starts fresh', (
    tester,
  ) async {
    final assessment = AssessmentProvider(_SavedAssessmentRepository());
    assessment.bindAuthenticatedUser('student-1');
    assessment.startStudentAssessment(userId: 'student-1');
    final oldSubmissionId = assessment.v4SubmissionId;
    await assessment.saveStudentAssessmentForUser('student-1');
    await tester.pumpWidget(_app(assessment));
    await tester.pump();
    expect(find.text('Before you start'), findsOneWidget);
    await tester.ensureVisible(find.text('I understand, start assessment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I understand, start assessment'));
    await tester.pump();
    expect(assessment.v4SubmissionId, isNot(oldSubmissionId));
    expect(assessment.studentQuestionIndex, 0);
  });

  testWidgets('Not now returns home when assessment is the only route', (
    tester,
  ) async {
    final assessment = AssessmentProvider(AssessmentRepository());
    await tester.pumpWidget(_app(assessment));
    await tester.pump();
    await tester.ensureVisible(find.text('Not now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('Home destination'), findsOneWidget);
    expect(assessment.hasStudentAssessmentStarted, isFalse);
  });

  testWidgets('Not now pops to the previous route when one exists', (
    tester,
  ) async {
    final assessment = AssessmentProvider(AssessmentRepository());
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AssessmentProvider>.value(value: assessment),
          ChangeNotifierProvider<AuthProvider>(create: (_) => _AuthProvider()),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(
                  context,
                ).pushNamed(RouteNames.studentAssessment),
                child: const Text('Open assessment'),
              ),
            ),
          ),
          routes: {
            RouteNames.studentAssessment: (_) =>
                const StudentAssessmentScreen(),
          },
        ),
      ),
    );
    await tester.tap(find.text('Open assessment'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Not now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('Open assessment'), findsOneWidget);
    expect(assessment.hasStudentAssessmentStarted, isFalse);
  });

  testWidgets(
    'direct entry syncs Teaching and Non-Teaching roles from authenticated UserProvider',
    (tester) async {
      for (final entry in const [
        (
          uid: 'teaching-1',
          populationRole: PopulationRole.teaching,
          legacyRole: 'faculty',
          expectedRole: AssessmentRole.faculty,
          expectedV4Title: 'Teaching Work Well-Being Reflection',
        ),
        (
          uid: 'nonteaching-1',
          populationRole: PopulationRole.nonTeaching,
          legacyRole: 'staff',
          expectedRole: AssessmentRole.staff,
          expectedV4Title: 'Work Well-Being Reflection',
        ),
      ]) {
        final assessment = AssessmentProvider(AssessmentRepository());
        final userProvider = UserProvider(UserRepository())
          ..setUser(
            UserModel(
              id: entry.uid,
              email: '${entry.uid}@ucu.edu.ph',
              name: 'Demo Employee',
              role: entry.legacyRole,
              populationRole: entry.populationRole,
              declaredRole: entry.populationRole,
            ),
          );

        await tester.pumpWidget(
          MultiProvider(
            key: ValueKey(entry.uid),
            providers: [
              ChangeNotifierProvider<AssessmentProvider>.value(
                value: assessment,
              ),
              ChangeNotifierProvider<AuthProvider>(
                create: (_) => _AuthProvider(uid: entry.uid),
              ),
              ChangeNotifierProvider<UserProvider>.value(value: userProvider),
            ],
            child: MaterialApp(
              home: StudentAssessmentScreen(key: ValueKey(entry.uid)),
            ),
          ),
        );
        await tester.pump();

        expect(assessment.selectedRole, entry.expectedRole);

        await tester.ensureVisible(find.text('I understand, start assessment'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('I understand, start assessment'));
        await tester.pump();

        expect(assessment.hasStudentAssessmentStarted, isTrue);
        expect(assessment.selectedRole, entry.expectedRole);
        if (assessment.isV4FullAssessment) {
          expect(assessment.activeAssessmentTitle, entry.expectedV4Title);
        }
      }
    },
  );
}

Widget _app(AssessmentProvider assessment) => MultiProvider(
  providers: [
    ChangeNotifierProvider<AssessmentProvider>.value(value: assessment),
    ChangeNotifierProvider<AuthProvider>(create: (_) => _AuthProvider()),
  ],
  child: MaterialApp(
    home: const StudentAssessmentScreen(),
    routes: {
      RouteNames.home: (_) => const Scaffold(body: Text('Home destination')),
    },
  ),
);

class _AuthProvider extends AuthProvider {
  _AuthProvider({String uid = 'student-1'}) : super(_AuthRepository(uid: uid));
}

class _AuthRepository extends AuthRepository {
  _AuthRepository({this.uid = 'student-1'}) : super(AuthService());

  final String uid;

  @override
  String? get currentUserId => uid;
}

class _SavedAssessmentRepository extends AssessmentRepository {
  @override
  Future<Map<String, Object>> saveV4FullAssessment({
    required String userId,
    required String instrumentVersion,
    required List<StudentAssessmentAnswer> answers,
    required String submissionId,
  }) async => {'submissionId': submissionId};
}

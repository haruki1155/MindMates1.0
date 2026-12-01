import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/counseling/screens/pacc_counseling_screen.dart';
import 'package:mind_mates/models/appointment_model.dart';
import 'package:mind_mates/models/profile_roles.dart';
import 'package:mind_mates/models/user_model.dart';
import 'package:mind_mates/providers/appointment_provider.dart';
import 'package:mind_mates/providers/user_provider.dart';
import 'package:mind_mates/repositories/appointment_repository.dart';
import 'package:mind_mates/repositories/user_repository.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
    'student Step 1 automatically assigns profile college and course as read-only and ignores stale drafts',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 3200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      FlutterSecureStorage.setMockInitialValues({
        'appointment_personal_v2_student_1': jsonEncode({
          'address': 'Saved Address',
          'course': 'Other',
        }),
      });

      final repo = _RecordingAppointmentRepository();
      const student = UserModel(
        id: 'student_1',
        email: 'nurse@example.com',
        firstName: 'Maria',
        middleName: 'C',
        lastName: 'Santos',
        department: 'College of Nursing',
        course: 'BS Nursing',
        populationRole: PopulationRole.student,
      );

      await tester.pumpWidget(_buildPaccApp(user: student, repository: repo));
      await tester.pumpAndSettle();

      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(find.byKey(const ValueKey('intake-college')), findsOneWidget);
      expect(find.text('College of Nursing'), findsOneWidget);

      final courseFinder = find.byKey(const ValueKey('intake-course'));
      expect(courseFinder, findsOneWidget);
      final courseFormField = tester.widget<TextFormField>(courseFinder);
      expect(courseFormField.enabled, isFalse);
      expect(courseFormField.controller!.text, 'BS Nursing');
      expect(
        find.text('Automatically assigned from your profile'),
        findsOneWidget,
      );

      await _fillCommonPersonalFields(tester);
      await _tapButton(tester, 'Continue to Counseling Details');
      await _completeCounselingAndSchedule(tester);

      expect(find.text('Review request'), findsOneWidget);
      expect(find.text('College of Nursing'), findsOneWidget);
      expect(find.text('BS Nursing'), findsOneWidget);

      await _tapButton(tester, 'Send appointment request');
      expect(repo.created, hasLength(1));
      expect(repo.created.single.course, 'BS Nursing');
      expect(repo.created.single.department, 'College of Nursing');
    },
  );

  testWidgets(
    'student Step 1 renders long catalog course names without overflow on narrow screens',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      FlutterSecureStorage.setMockInitialValues({});

      const student = UserModel(
        id: 'student_long',
        email: 'edu@example.com',
        firstName: 'Ana',
        lastName: 'Reyes',
        department: 'College of Education / College of Teacher Education',
        course:
            'Bachelor of Secondary Education - English, Filipino, Mathematics, Science, Social Studies',
        populationRole: PopulationRole.student,
      );

      await tester.pumpWidget(
        _buildPaccApp(
          user: student,
          repository: _RecordingAppointmentRepository(),
        ),
      );
      await tester.pumpAndSettle();

      final courseFormField = tester.widget<TextFormField>(
        find.byKey(const ValueKey('intake-course')),
      );
      expect(courseFormField.enabled, isFalse);
      expect(
        courseFormField.controller!.text,
        'Bachelor of Secondary Education - English, Filipino, Mathematics, Science, Social Studies',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'teaching user sees an editable text field for Course / Department and submits typed value',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 3200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      FlutterSecureStorage.setMockInitialValues({});

      final repo = _RecordingAppointmentRepository();
      const faculty = UserModel(
        id: 'teaching_1',
        email: 'prof@ucu.edu.ph',
        firstName: 'Jose',
        lastName: 'Rizal',
        department: 'College of Engineering and Architecture',
        position: 'Instructor',
        populationRole: PopulationRole.teaching,
      );

      await tester.pumpWidget(_buildPaccApp(user: faculty, repository: repo));
      await tester.pumpAndSettle();

      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(find.byKey(const ValueKey('intake-college')), findsNothing);
      expect(find.text('Course / Department*'), findsOneWidget);
      expect(find.text('Year Level*'), findsNothing);

      final courseFinder = find.byKey(const ValueKey('intake-course'));
      final courseFormField = tester.widget<TextFormField>(courseFinder);
      expect(courseFormField.enabled, isTrue);
      expect(courseFormField.controller!.text, isEmpty);

      await _fillCommonPersonalFields(tester, includeYearLevel: false);
      await _tapButton(tester, 'Continue to Counseling Details');
      expect(find.byKey(const ValueKey('intake')), findsOneWidget);

      await tester.enterText(courseFinder, 'BS Civil Engineering Faculty');
      await _tapButton(tester, 'Continue to Counseling Details');
      expect(find.byKey(const ValueKey('counselingDetails')), findsOneWidget);

      await _completeCounselingAndSchedule(tester);
      expect(find.text('Course / Department'), findsOneWidget);
      expect(find.text('BS Civil Engineering Faculty'), findsOneWidget);
      expect(find.text('Year level'), findsNothing);

      await _tapButton(tester, 'Send appointment request');
      expect(repo.created, hasLength(1));
      expect(repo.created.single.course, 'BS Civil Engineering Faculty');
      expect(repo.created.single.yearLevel, isNull);
      expect(
        repo.created.single.department,
        'College of Engineering and Architecture',
      );
    },
  );

  testWidgets(
    'non-teaching user sees an editable text field for Course / Office and autosaves draft',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 3200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      FlutterSecureStorage.setMockInitialValues({});

      final repo = _RecordingAppointmentRepository();
      const staff = UserModel(
        id: 'staff_1',
        email: 'staff@ucu.edu.ph',
        firstName: 'Elena',
        lastName: 'Cruz',
        sector: 'Registrar',
        position: 'Records Officer',
        populationRole: PopulationRole.nonTeaching,
      );

      await tester.pumpWidget(_buildPaccApp(user: staff, repository: repo));
      await tester.pumpAndSettle();

      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(find.text('Course / Office*'), findsOneWidget);
      expect(find.text('Year Level*'), findsNothing);

      final courseFinder = find.byKey(const ValueKey('intake-course'));
      expect(tester.widget<TextFormField>(courseFinder).enabled, isTrue);

      await tester.enterText(courseFinder, 'Registrar Records Unit');
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      // Reopen booking screen to confirm autosaved non-teaching course restores.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(_buildPaccApp(user: staff, repository: repo));
      await tester.pumpAndSettle();

      expect(
        tester.widget<TextFormField>(courseFinder).controller!.text,
        'Registrar Records Unit',
      );

      await _fillCommonPersonalFields(tester, includeYearLevel: false);
      await _tapButton(tester, 'Continue to Counseling Details');
      await _completeCounselingAndSchedule(tester);

      expect(find.text('Course / Office'), findsOneWidget);
      expect(find.text('Registrar Records Unit'), findsOneWidget);
      expect(find.text('Year level'), findsNothing);

      await _tapButton(tester, 'Send appointment request');
      expect(repo.created, hasLength(1));
      expect(repo.created.single.course, 'Registrar Records Unit');
      expect(repo.created.single.yearLevel, isNull);
      expect(repo.created.single.department, 'Registrar');
    },
  );
}

Widget _buildPaccApp({
  required UserModel user,
  required AppointmentRepository repository,
}) {
  final userProvider = UserProvider(_FakeUserRepository())..setUser(user);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<UserProvider>.value(value: userProvider),
      ChangeNotifierProvider(create: (_) => AppointmentProvider(repository)),
    ],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: PaccCounselingScreen(
        startBooking: true,
        showBottomNavigation: false,
        nowProvider: () => DateTime(2026, 4, 15, 9),
      ),
    ),
  );
}

Future<void> _fillCommonPersonalFields(
  WidgetTester tester, {
  bool includeYearLevel = true,
}) async {
  await tester.enterText(find.byKey(const ValueKey('intake-age')), '21');
  await tester.enterText(
    find.byKey(const ValueKey('intake-address')),
    'Urdaneta City',
  );
  await tester.enterText(
    find.byKey(const ValueKey('intake-contact')),
    '+63 912 345 6789',
  );
  await tester.enterText(
    find.byKey(const ValueKey('intake-facebook')),
    'facebook.com/testuser',
  );
  await _tapButton(tester, 'Female');
  if (includeYearLevel) {
    await _tapButton(tester, 'Third Year');
  }
}

Future<void> _completeCounselingAndSchedule(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey('intake-concern')),
    'Looking for guidance support.',
  );
  await _tapButton(tester, 'Email');
  await _tapButton(tester, 'No');
  await _tapButton(tester, 'Continue to Date & Time');

  await _tapButton(tester, '30');
  await tester.tap(find.byKey(const ValueKey('appointment-time-picker')));
  await _acceptTime(tester, 11);
  await _tapButton(tester, 'Continue to Confirm');
}

Future<void> _acceptTime(WidgetTester tester, int hour, {int minute = 0}) async {
  tester.view.physicalSize = const Size(430, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.keyboard_outlined));
  await tester.pumpAndSettle();
  final inputs = find.descendant(
    of: find.byType(TimePickerDialog),
    matching: find.byType(TextField),
  );
  await tester.enterText(inputs.at(0), hour.toString());
  await tester.enterText(inputs.at(1), minute.toString().padLeft(2, '0'));
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

Future<void> _tapButton(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

class _FakeUserRepository extends UserRepository {}

class _RecordingAppointmentRepository extends AppointmentRepository {
  final List<AppointmentModel> created = [];

  @override
  Future<List<AppointmentModel>> fetchAppointments(String userId) async =>
      const [];

  @override
  Stream<List<AppointmentModel>> watchAppointments(String userId) =>
      const Stream.empty();

  @override
  Future<List<AppointmentSlot>> getAvailableSlots(DateTime date) async => [
    AppointmentSlot(
      start: DateTime(date.year, date.month, date.day, 11),
      label: '11:00 AM',
    ),
  ];

  @override
  Future<AppointmentModel> createAppointment(
    AppointmentModel appointment, {
    String? requestId,
  }) async {
    final saved = appointment.copyWith(id: 'apt_${created.length + 1}');
    created.add(saved);
    return saved;
  }
}

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../database/firestore_collections.dart';
import '../features/quick_assessment/models/quick_assessment_models.dart';
import '../services/auth/auth_service.dart';
import '../services/firebase/firestore_service.dart';
import '../services/firebase/firebase_app_check_service.dart';
import '../services/firebase/firebase_callable_router.dart';
import '../services/firebase/callable_request_timeout.dart';
import '../services/firebase/firebase_runtime_diagnostics.dart';

typedef SchoolIdEmailResolver = Future<String> Function(String schoolId);
typedef EmailPasswordSignIn =
    Future<UserCredential> Function({
      required String email,
      required String password,
    });

class AuthRepository {
  AuthRepository(
    this._authService, {
    FirestoreService? firestoreService,
    FirebaseFunctions? functions,
    this.schoolIdEmailResolver,
    this.resolverTimeout = const Duration(seconds: 30),
    this.emailSignIn,
    this.signInTimeout = const Duration(seconds: 30),
  }) : _firestoreService = firestoreService ?? FirestoreService(),
       _providedFunctions = functions;

  final AuthService _authService;
  final FirestoreService _firestoreService;
  final FirebaseFunctions? _providedFunctions;
  final SchoolIdEmailResolver? schoolIdEmailResolver;
  final Duration resolverTimeout;
  final EmailPasswordSignIn? emailSignIn;
  final Duration signInTimeout;
  FirebaseFunctions get _functions =>
      _providedFunctions ??
      FirebaseFunctions.instanceFor(region: 'us-central1');

  String? get currentUserId => _authService.currentUser?.uid;
  String? get currentUserEmail => _authService.currentUser?.email;
  bool get currentUserEmailVerified =>
      _authService.currentUser?.emailVerified ?? false;
  String? get currentUserDisplayName => _authService.currentUserDisplayName;
  String? get currentUserPhotoUrl => _authService.currentUserPhotoUrl;
  Stream<String?> watchAuthenticatedUserIds() =>
      _authService.authStateChanges.map((user) => user?.uid);

  Future<String?> restoreCurrentUser() async {
    final user = await _authService.restoreCurrentUser();
    return user?.uid;
  }

  Future<void> reloadCurrentUser() => _authService.reloadCurrentUser();

  /// Reloads the account and forces a fresh ID token, so claims that changed on
  /// the server (such as `email_verified` after recovery-email verification)
  /// are visible to the app and to Firestore/Storage rules immediately.
  Future<void> refreshSession() => _authService.refreshSession();
  Future<void> sendEmailVerification() => _authService.sendEmailVerification();
  Future<void> cancelPendingRegistration() async {
    await _functions.routedCallable('cancelPendingRegistration').call<void>();
  }

  static const _authEmailDomain = 'mindmate.local';
  static const institutionalEmailDomain = 'ucu.edu.ph';
  static final RegExp employeeNumberPattern = RegExp(r'^[A-Z]{3}[0-9]{4}$');

  static String normalizeEmployeeNumber(String value) =>
      value.trim().toUpperCase();

  static bool isValidEmployeeNumber(String value) =>
      employeeNumberPattern.hasMatch(normalizeEmployeeNumber(value));

  static bool isSyntheticAuthEmail(String email) {
    final normalized = email.trim().toLowerCase();
    return normalized.endsWith('@$_authEmailDomain') ||
        normalized.endsWith('@$studentAuthAliasDomain');
  }

  /// Roster-activated students sign in with their Student ID. Their Firebase
  /// Auth email is this deterministic alias (never shown to the student, never
  /// used as a contact address); the real email is only a verified recovery
  /// contact. Mirrors `studentAuthAliasEmail` in the Functions code, which
  /// keeps the legacy [authEmailForSchoolId] alias untouched.
  static const studentAuthAliasDomain = 'students.mindmate.local';

  /// The single error code for every Student ID sign-in credential failure, so
  /// an unknown ID, a wrong password and a disabled account look identical.
  static const studentIdCredentialFailure = 'student-id-credential';
  static const _studentIdCredentialFailures = {
    'invalid-credential',
    'invalid-login-credentials',
    'wrong-password',
    'user-not-found',
    'user-disabled',
    'invalid-email',
  };

  // JavaScript (the server) expands these characters to several ASCII letters
  // when upper-casing; Dart does not. Mirroring them keeps the derived alias
  // identical on both sides for every input.
  static const _multiLetterUppercase = {
    'ß': 'SS',
    'ﬀ': 'FF',
    'ﬁ': 'FI',
    'ﬂ': 'FL',
    'ﬃ': 'FFI',
    'ﬄ': 'FFL',
    'ﬅ': 'ST',
    'ﬆ': 'ST',
    'ŉ': 'N',
    'ǰ': 'J',
    'ẖ': 'H',
    'ẗ': 'T',
    'ẘ': 'W',
    'ẙ': 'Y',
    'ẚ': 'A',
  };

  static String studentAuthAliasEmail(String studentId) {
    final upper = StringBuffer();
    for (final rune in studentId.trim().runes) {
      final character = String.fromCharCode(rune);
      upper.write(
        _multiLetterUppercase[character] ?? character.toUpperCase(),
      );
    }
    final canonical = upper.toString().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (canonical.length < 3 || canonical.length > 40) {
      throw FirebaseAuthException(code: studentIdCredentialFailure);
    }
    return '${canonical.toLowerCase()}@$studentAuthAliasDomain';
  }

  static bool isStudentAuthAlias(String? email) =>
      email != null &&
      email.trim().toLowerCase().endsWith('@$studentAuthAliasDomain');

  /// Signs in with Student ID + password through Firebase Auth using the
  /// derived alias. No server lookup is made and nothing is retried: an unknown
  /// ID, wrong password or disabled account all fail with the same error.
  Future<UserCredential> signInWithStudentId({
    required String studentId,
    required String password,
  }) async {
    final email = studentAuthAliasEmail(studentId);
    try {
      return await signInWithEmail(email: email, password: password);
    } on FirebaseAuthException catch (error) {
      if (_studentIdCredentialFailures.contains(error.code)) {
        throw FirebaseAuthException(code: studentIdCredentialFailure);
      }
      rethrow;
    }
  }

  static bool isInstitutionalEmployeeEmail(String email) {
    final normalized = email.trim().toLowerCase();
    final parts = normalized.split('@');
    return parts.length == 2 &&
        parts.first.isNotEmpty &&
        parts.last == institutionalEmailDomain;
  }

  static AssessmentRole registrationRoleForEmail(String email) =>
      isInstitutionalEmployeeEmail(email)
      ? AssessmentRole.faculty
      : AssessmentRole.student;

  static String authEmailForSchoolId(String schoolId) {
    final normalized = schoolId
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '.')
        .replaceAll(RegExp(r'\.+'), '.')
        .replaceAll(RegExp(r'^\.|\.$'), '');
    final localPart = normalized.isEmpty ? 'user' : normalized;
    return '$localPart@$_authEmailDomain';
  }

  Future<UserCredential> signIn({
    required String schoolId,
    required String password,
  }) async {
    final identifier = schoolId.trim();
    final String email;
    if (identifier.contains('@')) {
      final normalized = identifier.toLowerCase();
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(normalized) ||
          isSyntheticAuthEmail(normalized)) {
        throw FirebaseAuthException(code: 'invalid-credential');
      }
      email = normalized;
    } else {
      email = await resolveAuthEmailForSchoolId(identifier);
    }
    return runBoundedCallable<UserCredential>(
      operation: 'firebase_auth_sign_in',
      timeout: signInTimeout,
      request: () {
        final signIn = emailSignIn;
        return signIn != null
            ? signIn(email: email, password: password)
            : _authService.signIn(email: email, password: password);
      },
    );
  }

  /// Signs in with an explicit email address (used right after activation).
  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) {
    return runBoundedCallable<UserCredential>(
      operation: 'firebase_auth_sign_in',
      timeout: signInTimeout,
      request: () {
        final signIn = emailSignIn;
        return signIn != null
            ? signIn(email: email, password: password)
            : _authService.signIn(email: email, password: password);
      },
    );
  }

  Future<String> resolveAuthEmailForSchoolId(String schoolId) async {
    final identifier = schoolId.trim();
    if (identifier.isEmpty || identifier.contains('@')) {
      throw FirebaseAuthException(code: 'invalid-credential');
    }
    return runBoundedCallable<String>(
      operation: 'school_id_resolver',
      timeout: resolverTimeout,
      request: () async {
        final resolver = schoolIdEmailResolver;
        if (resolver != null) return resolver(identifier);
        final response = await _functions
            .routedCallable(
              'resolveSchoolIdAuthEmail',
              options: HttpsCallableOptions(timeout: resolverTimeout),
            )
            .call({'schoolId': identifier});
        final data = response.data;
        final email = data is Map ? data['email']?.toString().trim() : null;
        if (email == null || email.isEmpty) {
          throw FirebaseAuthException(code: 'invalid-credential');
        }
        return email;
      },
    );
  }

  Future<void> sendPasswordResetForSchoolId(String schoolId) async {
    final identifier = schoolId.trim();
    if (identifier.contains('@')) {
      final normalized = identifier.toLowerCase();
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(normalized) ||
          isSyntheticAuthEmail(normalized)) {
        throw FirebaseAuthException(code: 'invalid-email');
      }
      await _authService.sendPasswordResetEmail(normalized);
      return;
    }
    final email = await resolveAuthEmailForSchoolId(identifier);
    if (email.toLowerCase().endsWith('@$_authEmailDomain')) {
      throw FirebaseAuthException(
        code: 'password-reset-unavailable',
        message:
            'This older account has no verified recovery email. Contact MindMate support.',
      );
    }
    await _authService.sendPasswordResetEmail(email);
  }

  Future<UserCredential> signInWithGoogle() => _authService.signInWithGoogle();

  Future<UserCredential> signUp({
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
    return _signUpWithEmail(
      email: authEmailForSchoolId(schoolId),
      password: password,
      firstName: firstName,
      lastName: lastName,
      schoolId: schoolId,
      department: department,
      course: course,
      sector: sector,
      employeeId: employeeId,
      yearLevel: yearLevel,
      position: position,
      middleName: middleName,
      role: role,
      dateOfBirth: dateOfBirth,
      gender: gender,
    );
  }

  Future<UserCredential> signUpWithEmail({
    required String email,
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
  }) => _signUpWithEmail(
    email: email,
    password: password,
    firstName: firstName,
    lastName: lastName,
    schoolId: schoolId,
    department: department,
    course: course,
    sector: sector,
    employeeId: employeeId,
    yearLevel: yearLevel,
    position: position,
    middleName: middleName,
    role: role,
    dateOfBirth: dateOfBirth,
    gender: gender,
  );

  Future<UserCredential> _signUpWithEmail({
    required String email,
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
    final authEmail = email.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(authEmail)) {
      throw FirebaseAuthException(
        code: 'invalid-email',
        message: 'Enter a valid email address.',
      );
    }
    // Avoid creating an Auth-only account when this installation cannot call
    // the App Check-enforced profile provisioning backend.
    FirebaseRuntimeDiagnostics.log(event: 'signup_app_check_preflight_started');
    try {
      await FirebaseAppCheckService.refreshToken();
      await FirebaseAppCheckService.requireToken();
      FirebaseRuntimeDiagnostics.log(
        event: 'signup_app_check_preflight_succeeded',
      );
    } catch (error, stackTrace) {
      FirebaseRuntimeDiagnostics.log(
        event: 'signup_app_check_preflight_failed',
        error: error,
        errorCode: 'app-check',
      );
      Error.throwWithStackTrace(SignupAppCheckException(error), stackTrace);
    }
    late final UserCredential credential;
    try {
      FirebaseRuntimeDiagnostics.log(event: 'signup_auth_creation_started');
      credential = await _authService.signUp(
        email: authEmail,
        password: password,
      );
      FirebaseRuntimeDiagnostics.log(event: 'signup_auth_creation_succeeded');
    } on FirebaseAuthException catch (error) {
      FirebaseRuntimeDiagnostics.log(
        event: 'signup_auth_creation_failed',
        error: error,
      );
      if (error.code != 'email-already-in-use') rethrow;

      // A previous signup may have created the Auth account before profile
      // provisioning was interrupted. Authenticate that account and repair it
      // only when its Firestore profile is genuinely missing.
      try {
        credential = await _authService.signIn(
          email: authEmail,
          password: password,
        );
      } on FirebaseAuthException catch (signInError) {
        // Keep the original registration conflict when the submitted password
        // does not belong to the existing account. Exposing the sign-in error
        // here incorrectly suggests that a new registration can continue by
        // changing its password and hides the actual duplicate email.
        if ({
          'invalid-credential',
          'wrong-password',
          'user-not-found',
        }.contains(signInError.code)) {
          throw FirebaseAuthException(
            code: 'email-already-in-use',
            message:
                'This email address is already registered. Sign in or use a different email address.',
          );
        }
        rethrow;
      }
      final recoveredUser = credential.user;
      Map<String, dynamic>? existingProfile;
      if (recoveredUser != null) {
        try {
          existingProfile = await _firestoreService.getDocument(
            FirestoreCollections.users,
            recoveredUser.uid,
          );
        } catch (profileError, stackTrace) {
          Error.throwWithStackTrace(
            SignupProfileLookupException(recoveredUser.uid, profileError),
            stackTrace,
          );
        }
      }
      if (existingProfile != null) {
        throw FirebaseAuthException(
          code: 'email-already-in-use',
          message: 'An account already exists for this School ID.',
        );
      }
    }
    final user = credential.user;

    if (user != null) {
      try {
        await _saveProfile(
          uid: user.uid,
          authEmail: authEmail,
          firstName: firstName,
          lastName: lastName,
          schoolId: schoolId,
          department: department,
          course: course,
          sector: sector,
          employeeId: employeeId,
          yearLevel: yearLevel,
          position: position,
          middleName: middleName,
          role: role,
          dateOfBirth: dateOfBirth,
          gender: gender,
        );
      } catch (error, stackTrace) {
        Error.throwWithStackTrace(
          SignupProfileProvisioningException(user.uid, error),
          stackTrace,
        );
      }
    }

    return credential;
  }

  Future<String> completeProfileSetup({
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
    final uid = currentUserId;
    final authEmail = currentUserEmail;
    if (uid == null || authEmail == null || authEmail.trim().isEmpty) {
      throw StateError('The pending signup session is no longer available.');
    }
    try {
      await _saveProfile(
        uid: uid,
        authEmail: authEmail,
        firstName: firstName,
        lastName: lastName,
        schoolId: schoolId,
        department: department,
        course: course,
        sector: sector,
        employeeId: employeeId,
        yearLevel: yearLevel,
        position: position,
        middleName: middleName,
        role: role,
        dateOfBirth: dateOfBirth,
        gender: gender,
      );
    } catch (error, stackTrace) {
      Error.throwWithStackTrace(
        SignupProfileProvisioningException(uid, error),
        stackTrace,
      );
    }
    return uid;
  }

  Future<String> completeFederatedProfileSetup({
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
    final user = _authService.currentUser;
    if (user == null ||
        user.email == null ||
        isSyntheticAuthEmail(user.email!)) {
      throw StateError('A Google-authenticated session is required.');
    }
    await _saveProfile(
      uid: user.uid,
      authEmail: user.email!,
      firstName: firstName,
      lastName: lastName,
      schoolId: schoolId,
      department: department,
      course: course,
      sector: sector,
      yearLevel: yearLevel,
      middleName: middleName,
      employeeId: employeeId,
      position: position,
      role: role,
      dateOfBirth: dateOfBirth,
      gender: gender,
    );
    return user.uid;
  }

  Future<void> _saveProfile({
    required String uid,
    required String authEmail,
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
    final populationRole = role?.populationRole;
    if (populationRole == null) {
      throw StateError('Choose an account role before creating the profile.');
    }
    if (_authService.currentUser?.uid != uid) {
      throw StateError('The authenticated signup session is unavailable.');
    }
    await _authService.currentUser!.getIdToken(true);
    await FirebaseAppCheckService.refreshToken();
    await FirebaseAppCheckService.requireToken();
    final response = await _functions
        .routedCallable('provisionAppUserProfile')
        .call({
          'firstName': firstName.trim(),
          'middleName': middleName?.trim() ?? '',
          'lastName': lastName.trim(),
          'name': [
            firstName.trim(),
            if ((middleName ?? '').trim().isNotEmpty) middleName!.trim(),
            lastName.trim(),
          ].join(' '),
          'employeeId': (employeeId ?? '').trim().isEmpty
              ? ''
              : normalizeEmployeeNumber(employeeId!),
          'department': department.trim(),
          'course': course.trim(),
          'yearLevel': yearLevel?.trim() ?? '',
          'sector': sector?.trim() ?? '',
          'position': position?.trim() ?? '',
          'populationRole': populationRole.storedValue,
          'schoolId': schoolId.trim(),
          if (dateOfBirth != null)
            'dateOfBirth': dateOfBirth.toUtc().toIso8601String(),
          'gender': gender?.trim() ?? '',
        });
    final responseData = response.data;
    FirebaseRuntimeDiagnostics.log(
      event: 'signup_profile_provisioned',
      correlationId: responseData is Map
          ? responseData['correlationId']?.toString()
          : null,
    );
  }

  Future<void> signOut() {
    return _authService.signOut();
  }
}

class SignupProfileProvisioningException implements Exception {
  const SignupProfileProvisioningException(this.userId, this.cause);

  final String userId;
  final Object cause;

  @override
  String toString() => 'Account created, but profile setup failed: $cause';
}

class SignupAppCheckException implements Exception {
  const SignupAppCheckException(this.cause);

  final Object cause;

  @override
  String toString() => 'Firebase App Check preflight failed (code=app-check).';
}

class SignupProfileLookupException implements Exception {
  const SignupProfileLookupException(this.userId, this.cause);

  final String userId;
  final Object cause;

  @override
  String toString() =>
      'Signed in, but the existing profile check failed: $cause';
}

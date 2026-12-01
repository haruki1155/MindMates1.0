import 'dart:async';

import 'package:flutter/foundation.dart';

import '../features/quick_assessment/models/quick_assessment_models.dart';
import '../models/student_roster_models.dart';
import '../repositories/auth_repository.dart';
import '../repositories/student_roster_repository.dart';
import '../services/firebase/firebase_error_message.dart';

enum SignupState {
  idle,
  complete,
  appCheckRejected,
  profileSetupPending,
  profileLookupPending,
  duplicateEmail,
  duplicateSchoolId,
  networkFailed,
  authenticationFailed,
}

/// Thrown when the roster activation succeeded but the follow-up sign-in
/// failed, so the account exists and the student should sign in normally.
class StudentActivationSignInException implements Exception {
  const StudentActivationSignInException();
}

class AuthProvider extends ChangeNotifier {
  AuthProvider(
    this._repository, {
    this.onSessionCleared,
    this.signOutCleanupTimeout = const Duration(seconds: 5),
    StudentRosterRepository? rosterRepository,
    // ignore: prefer_initializing_formals
  }) : _rosterRepository = rosterRepository;

  final AuthRepository _repository;
  final StudentRosterRepository? _rosterRepository;
  final VoidCallback? onSessionCleared;
  final Duration signOutCleanupTimeout;

  bool _isAuthenticated = false;
  bool _isLoading = false;
  String? _userId;
  String? _errorMessage;
  String? _registrationEmail;
  String? _pendingSignupSchoolId;
  SignupState _signupState = SignupState.idle;
  StreamSubscription<String?>? _authSubscription;
  bool _requiresExplicitReauthentication = false;

  bool get isAuthenticated => _isAuthenticated;
  bool get isLoading => _isLoading;
  String? get userId => _requiresExplicitReauthentication
      ? null
      : _userId ?? _repository.currentUserId;

  /// The current Firebase user ID, excluding any cached provider state.
  String? get authenticatedUserId =>
      _requiresExplicitReauthentication ? null : _repository.currentUserId;
  String? get currentUserEmail {
    try {
      return _repository.currentUserEmail;
    } catch (_) {
      return null;
    }
  }

  bool get currentUserEmailVerified {
    try {
      return _repository.currentUserEmailVerified;
    } catch (_) {
      return false;
    }
  }

  /// True for a roster-activated student whose Firebase Auth email is the
  /// internal Student ID alias.
  bool get currentUserIsStudentAlias =>
      AuthRepository.isStudentAuthAlias(currentUserEmail);

  /// The Auth email to show or use as a contact address. It is null for the
  /// internal Student ID alias, which must never be displayed or mailed.
  String? get currentUserContactEmail =>
      currentUserIsStudentAlias ? null : currentUserEmail;

  Future<void> reloadCurrentUser() => _repository.reloadCurrentUser();
  Future<void> sendEmailVerification() => _repository.sendEmailVerification();
  Future<void> cancelPendingRegistration() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _repository.cancelPendingRegistration();
      try {
        await _repository.signOut();
      } catch (error, stackTrace) {
        FirebaseErrorMessage.log(
          error,
          stackTrace,
          area:
              'Local sign-out after pending registration cancellation failed.',
        );
      }
      _clearSession(notify: false);
    } catch (error, stackTrace) {
      FirebaseErrorMessage.log(
        error,
        stackTrace,
        area: 'Pending registration cancellation failed.',
      );
      _errorMessage = FirebaseErrorMessage.describe(
        error,
        fallback:
            'Unable to cancel this pending registration. Please try again.',
      );
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Student ID + password sign-in (the primary student credential).
  Future<String?> signInWithStudentId({
    required String studentId,
    required String password,
  }) async {
    return _runAuthAction(() async {
      final credential = await _repository.signInWithStudentId(
        studentId: studentId,
        password: password,
      );
      return credential.user?.uid ?? _repository.currentUserId;
    }, signOutOnFailure: true);
  }

  /// Emails a one-time code to the signed-in student's recovery address.
  Future<RecoveryCodeRequest> requestRecoveryEmailCode() =>
      (_rosterRepository ?? StudentRosterRepository())
          .requestRecoveryEmailCode();

  /// Verifies the emailed code, then refreshes the session so the verified
  /// state and fresh ID token are visible immediately.
  Future<void> confirmRecoveryEmailCode(String code) async {
    await (_rosterRepository ?? StudentRosterRepository())
        .confirmRecoveryEmailCode(code);
    await _repository.refreshSession();
  }

  /// Student ID password recovery. Always reports the same outcome for any
  /// Student ID; the link goes only to a verified recovery email.
  Future<bool> sendPasswordResetForStudentId(String studentId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await (_rosterRepository ?? StudentRosterRepository())
          .requestPasswordResetForStudentId(studentId);
      return true;
    } catch (error, stackTrace) {
      FirebaseErrorMessage.log(
        error,
        stackTrace,
        area: 'Student ID password reset failed.',
      );
      _errorMessage = FirebaseErrorMessage.describe(
        error,
        fallback: 'Unable to send a password reset link. Please try again.',
      );
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> sendPasswordResetForSchoolId(String schoolId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _repository.sendPasswordResetForSchoolId(schoolId);
      return true;
    } catch (error, stackTrace) {
      FirebaseErrorMessage.log(
        error,
        stackTrace,
        area: 'Password reset failed.',
      );
      _errorMessage = FirebaseErrorMessage.describe(
        error,
        fallback: 'Unable to send a password reset link. Please try again.',
      );
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setRegistrationEmail(String email) => _registrationEmail = email.trim();
  String? get currentUserDisplayName => _repository.currentUserDisplayName;
  String? get currentUserPhotoUrl => _repository.currentUserPhotoUrl;
  String? get errorMessage => _errorMessage;
  SignupState get signupState => _signupState;
  bool get hasPendingProfileSetup =>
      _signupState == SignupState.profileSetupPending;
  bool get hasPendingProfileLookup =>
      _signupState == SignupState.profileLookupPending;

  void monitorAuthState() {
    _authSubscription ??= _repository.watchAuthenticatedUserIds().listen((id) {
      if (id == null || id.isEmpty) {
        _clearSession();
        return;
      }
      if (_requiresExplicitReauthentication) return;
      if (_userId == id && _isAuthenticated) return;
      _userId = id;
      _isAuthenticated = true;
      notifyListeners();
    });
  }

  String? hydrateCurrentUser() {
    if (_requiresExplicitReauthentication) return null;
    final id = _repository.currentUserId;
    if (id == null || id.isEmpty) {
      _clearSession();
      return null;
    }

    _userId = id;
    _isAuthenticated = true;
    notifyListeners();
    return id;
  }

  Future<String?> restoreCurrentUser() async {
    if (_requiresExplicitReauthentication) return null;
    String? id = _repository.currentUserId;
    if (id == null) {
      try {
        id = await _repository.restoreCurrentUser();
      } catch (error, stackTrace) {
        FirebaseErrorMessage.log(
          error,
          stackTrace,
          area: 'Restoring Firebase Auth session failed.',
        );
        return null;
      }
    }
    if (id == null || id.isEmpty) {
      _clearSession();
      return null;
    }
    _userId = id;
    _isAuthenticated = true;
    notifyListeners();
    return id;
  }

  Future<String?> resolveAuthenticatedUserId() async {
    final liveId = authenticatedUserId;
    if (liveId != null && liveId.isNotEmpty) return liveId;
    return restoreCurrentUser();
  }

  void setAuthenticated(bool value) {
    _isAuthenticated = value;
    notifyListeners();
  }

  Future<String?> signIn({
    required String schoolId,
    required String password,
  }) async {
    return _runAuthAction(() async {
      final credential = await _repository.signIn(
        schoolId: schoolId,
        password: password,
      );
      return credential.user?.uid ?? _repository.currentUserId;
    }, signOutOnFailure: true);
  }

  /// Starts no-code account setup for a roster record and signs in with the
  /// new credentials. The roster record is only claimed once the personal email
  /// is verified ([completeStudentAccountSetup]). Throws
  /// [StudentActivationException] when the server rejects the details and
  /// [StudentActivationSignInException] when the sign-in afterwards failed.
  Future<void> startStudentAccountSetup({
    required String studentNo,
    required String firstName,
    required String middleName,
    required String lastName,
    required String dateOfBirthKey,
    String? email,
    required String password,
  }) async {
    _requiresExplicitReauthentication = false;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final repository = _rosterRepository ?? StudentRosterRepository();
      final String activatedEmail;
      try {
        activatedEmail = await repository.startAccountSetup(
          studentNo: studentNo,
          firstName: firstName,
          middleName: middleName,
          lastName: lastName,
          dateOfBirthKey: dateOfBirthKey,
          email: email,
          password: password,
        );
      } on StudentActivationException {
        rethrow;
      } catch (error, stackTrace) {
        FirebaseErrorMessage.log(
          error,
          stackTrace,
          area: 'Student activation failed.',
        );
        throw const StudentActivationException(
          StudentActivationFailure.unknown,
        );
      }
      try {
        final credential = await _repository.signInWithEmail(
          email: activatedEmail,
          password: password,
        );
        final id = credential.user?.uid ?? _repository.currentUserId;
        if (id == null || id.isEmpty) {
          throw StateError('Unable to identify authenticated user.');
        }
        _userId = id;
        _isAuthenticated = true;
      } catch (error, stackTrace) {
        FirebaseErrorMessage.log(
          error,
          stackTrace,
          area: 'Sign-in after student activation failed.',
        );
        throw const StudentActivationSignInException();
      }
      // The alias cannot receive mail: the verification screen requests the
      // emailed code for the personal email itself.
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Submits the verified setup for PACC approval. Returns `approved` once an
  /// administrator has approved it, otherwise `awaiting-approval`. Idempotent.
  Future<String> completeStudentAccountSetup() =>
      (_rosterRepository ?? StudentRosterRepository()).completeAccountSetup();

  Future<String?> signInWithGoogle() {
    return _runAuthAction(() async {
      final credential = await _repository.signInWithGoogle();
      return credential.user?.uid ?? _repository.currentUserId;
    }, signOutOnFailure: true);
  }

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
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final String? id;
      if (hasPendingProfileSetup &&
          _repository.currentUserId != null &&
          _pendingSignupSchoolId == schoolId.trim()) {
        id = await _repository.completeProfileSetup(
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
      } else {
        final credential = _registrationEmail?.isNotEmpty == true
            ? await _repository.signUpWithEmail(
                email: _registrationEmail!,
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
              )
            : await _repository.signUp(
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
        id = credential.user?.uid ?? _repository.currentUserId;
      }
      if (id == null || id.isEmpty) {
        throw StateError('Unable to identify authenticated user.');
      }

      _userId = id;
      _isAuthenticated = true;
      _signupState = SignupState.complete;
      _pendingSignupSchoolId = null;
      return id;
    } on SignupAppCheckException catch (error, stackTrace) {
      _clearSession(notify: false);
      _signupState = SignupState.appCheckRejected;
      FirebaseErrorMessage.log(
        error,
        stackTrace,
        area: 'Signup App Check preflight failed.',
      );
      try {
        await _repository.signOut();
      } catch (signOutError, signOutStackTrace) {
        FirebaseErrorMessage.log(
          signOutError,
          signOutStackTrace,
          area: 'Cleanup sign-out failed.',
        );
      }
      _errorMessage = FirebaseErrorMessage.appCheckMessage();
      return null;
    } on SignupProfileProvisioningException catch (error, stackTrace) {
      _userId = error.userId;
      _pendingSignupSchoolId = schoolId.trim();
      _isAuthenticated = _repository.currentUserId == error.userId;
      _signupState = SignupState.profileSetupPending;
      FirebaseErrorMessage.log(
        error,
        stackTrace,
        area: 'Signup profile provisioning failed.',
      );
      _errorMessage =
          '${FirebaseErrorMessage.describe(error.cause, fallback: 'Your account was created, but profile setup is incomplete.')} Your account is signed in; tap Retry profile setup.';
      return null;
    } on SignupProfileLookupException catch (error, stackTrace) {
      _userId = error.userId;
      _isAuthenticated = _repository.currentUserId == error.userId;
      _signupState = SignupState.profileLookupPending;
      FirebaseErrorMessage.log(
        error,
        stackTrace,
        area: 'Existing signup profile lookup failed.',
      );
      _errorMessage =
          '${FirebaseErrorMessage.describe(error.cause, fallback: 'Your account is signed in, but its profile could not be checked.')} Tap Retry account check.';
      return null;
    } catch (error, stackTrace) {
      _clearSession(notify: false);
      _signupState = _failedSignupState(error);
      FirebaseErrorMessage.log(error, stackTrace, area: 'Signup failed.');
      try {
        await _repository.signOut();
      } catch (signOutError, signOutStackTrace) {
        FirebaseErrorMessage.log(
          signOutError,
          signOutStackTrace,
          area: 'Cleanup sign-out failed.',
        );
      }
      _errorMessage = FirebaseErrorMessage.describe(
        error,
        fallback: 'Unable to create account. Please try again.',
      );
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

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
  }) {
    return _runAuthAction(
      () => _repository.completeFederatedProfileSetup(
        firstName: firstName,
        lastName: lastName,
        schoolId: schoolId,
        department: department,
        course: course,
        yearLevel: yearLevel,
        dateOfBirth: dateOfBirth,
        middleName: middleName,
        sector: sector,
        employeeId: employeeId,
        position: position,
        role: role,
        gender: gender,
      ),
    );
  }

  SignupState _failedSignupState(Object error) {
    if (FirebaseErrorMessage.isAppCheckFailure(error)) {
      return SignupState.appCheckRejected;
    }
    if (FirebaseErrorMessage.codeOf(error) == 'email-already-in-use') {
      return SignupState.duplicateEmail;
    }
    if (FirebaseErrorMessage.isNetworkFailure(error)) {
      return SignupState.networkFailed;
    }
    return SignupState.authenticationFailed;
  }

  Future<void> signOut() async {
    await _repository.signOut();
    _requiresExplicitReauthentication = false;
    _clearSession(notify: false);
    notifyListeners();
  }

  void _clearSession({bool notify = true}) {
    _isAuthenticated = false;
    _userId = null;
    _registrationEmail = null;
    _pendingSignupSchoolId = null;
    _signupState = SignupState.idle;
    onSessionCleared?.call();
    if (notify) notifyListeners();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<String?> _runAuthAction(
    Future<String?> Function() action, {
    bool signOutOnFailure = false,
  }) async {
    _requiresExplicitReauthentication = false;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final id = await action();
      if (id == null || id.isEmpty) {
        throw StateError('Unable to identify authenticated user.');
      }

      _userId = id;
      _isAuthenticated = true;
      return id;
    } catch (error, stackTrace) {
      _clearSession(notify: false);
      _requiresExplicitReauthentication = signOutOnFailure;
      FirebaseErrorMessage.log(
        error,
        stackTrace,
        area: 'Authentication action failed.',
      );
      if (signOutOnFailure) {
        try {
          await _repository.signOut().timeout(signOutCleanupTimeout);
        } catch (signOutError, signOutStackTrace) {
          FirebaseErrorMessage.log(
            signOutError,
            signOutStackTrace,
            area: 'Cleanup sign-out failed.',
          );
        }
      }
      _errorMessage = FirebaseErrorMessage.describe(
        error,
        fallback: 'Something went wrong. Please try again.',
      );
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}

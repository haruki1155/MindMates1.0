import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/appointment_model.dart';
import '../repositories/appointment_repository.dart';
import '../services/firebase/firebase_error_message.dart';

class AppointmentProvider extends ChangeNotifier {
  AppointmentProvider(this._repository);

  final AppointmentRepository _repository;

  List<AppointmentModel> _appointments = [];
  bool _isLoading = false;
  bool _isSaving = false;
  String? _errorMessage;
  String? _slotAvailabilityMessage;
  String? _loadedUserId;
  int _loadGeneration = 0;
  StreamSubscription<List<AppointmentModel>>? _subscription;

  List<AppointmentModel> get appointments => List.unmodifiable(_appointments);
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get errorMessage => _errorMessage;
  String? get slotAvailabilityMessage => _slotAvailabilityMessage;
  String? get loadedUserId => _loadedUserId;

  Future<void> loadAppointments(String userId) async {
    final generation = ++_loadGeneration;
    if (_loadedUserId != userId) {
      _loadedUserId = userId;
      _appointments = [];
    }
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final appointments = await _repository.fetchAppointments(userId);
      if (generation != _loadGeneration || _loadedUserId != userId) return;
      _appointments = appointments
          .where((appointment) => appointment.userId == userId)
          .toList(growable: false);
    } catch (_) {
      if (generation != _loadGeneration || _loadedUserId != userId) return;
      _errorMessage = 'Unable to load appointments.';
    } finally {
      if (generation == _loadGeneration && _loadedUserId == userId) {
        _isLoading = false;
        notifyListeners();
      }
    }
    await _subscribe(userId);
  }

  Future<void> _subscribe(String userId) async {
    await _subscription?.cancel();
    _subscription = _repository
        .watchAppointments(userId)
        .listen(
          (appointments) {
            if (_loadedUserId != userId) return;
            _appointments = appointments;
            _errorMessage = null;
            _isLoading = false;
            notifyListeners();
          },
          onError: (_) {
            if (_loadedUserId != userId) return;
            _errorMessage = 'Unable to keep appointments up to date.';
            notifyListeners();
          },
        );
  }

  Future<bool> createAppointment(
    AppointmentModel appointment, {
    String? requestId,
  }) async {
    if (_isSaving) return false;
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final created = await _repository.createAppointment(
        appointment,
        requestId: requestId,
      );
      if (created.userId != appointment.userId) {
        throw StateError('Appointment owner mismatch.');
      }
      final existing = _loadedUserId == appointment.userId
          ? _appointments
          : const <AppointmentModel>[];
      _loadedUserId = appointment.userId;
      final parentId = created.parentAppointmentId?.trim() ?? '';
      final merged = <AppointmentModel>[];
      for (final item in [created, ...existing]) {
        if (item.userId != appointment.userId ||
            (item.id.isNotEmpty &&
                merged.any((entry) => entry.id == item.id))) {
          continue;
        }
        merged.add(
          parentId.isNotEmpty && item.id == parentId
              ? item.copyWith(
                  followUpStatus: 'booked',
                  followUpAppointmentId: created.id,
                )
              : item,
        );
      }
      _appointments = merged
        ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
      return true;
    } catch (error, stackTrace) {
      FirebaseErrorMessage.log(
        error,
        stackTrace,
        area: 'Appointment request failed.',
      );
      _errorMessage = FirebaseErrorMessage.describe(
        error,
        fallback: 'Unable to save appointment. Please try again.',
      );
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<List<AppointmentSlot>> getAvailableSlots(DateTime date) async {
    try {
      final slots = await _repository.getAvailableSlots(date);
      _slotAvailabilityMessage = _repository.lastSlotAvailabilityMessage;
      _errorMessage = null;
      return slots;
    } catch (error, stackTrace) {
      FirebaseErrorMessage.log(
        error,
        stackTrace,
        area: 'Appointment slots failed.',
      );
      _errorMessage = FirebaseErrorMessage.describe(
        error,
        fallback: 'Unable to load available appointment times.',
      );
      _slotAvailabilityMessage = FirebaseErrorMessage.codeOf(error) == 'internal'
          ? 'Appointment times could not be loaded. Retry, or ask PACC to check the published schedule.'
          : _errorMessage;
      notifyListeners();
      return const [];
    }
  }

  Future<bool> changeAgreement(AppointmentModel appointment, String action, String requestId, {String? reason}) async {
    if (_isSaving || _loadedUserId != appointment.userId || !appointment.hasScheduleRevision || !{'accept', 'cancel'}.contains(action)) return false;
    final generation = _loadGeneration;
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _repository.changeAgreement(appointment: appointment, action: action, requestId: requestId, reason: reason);
      return generation == _loadGeneration && _loadedUserId == appointment.userId;
    } catch (error) {
      if (generation == _loadGeneration) _errorMessage = FirebaseErrorMessage.describe(error, fallback: 'Unable to update this appointment. Please try again.');
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<bool> rescheduleAppointment(
    AppointmentModel appointment,
    DateTime selected,
    String requestId,
  ) async {
    if (_isSaving || _loadedUserId != appointment.userId || !appointment.hasScheduleRevision) return false;
    final generation = _loadGeneration;
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _repository.rescheduleAppointment(
        appointmentId: appointment.id,
        expectedScheduledAt: appointment.scheduledAt,
        expectedScheduleRevision: appointment.scheduleRevision,
        expectedProposalRevision: appointment.proposalRevision,
        scheduledAt: selected,
        requestId: requestId,
      );
      return generation == _loadGeneration && _loadedUserId == appointment.userId;
    } catch (error) {
      if (generation != _loadGeneration || _loadedUserId != appointment.userId) return false;
      _errorMessage = FirebaseErrorMessage.describe(
        error,
        fallback: 'Unable to change the appointment. Please try again.',
      );
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  // ignore: unused_element
  Future<bool> _performAction(Future<void> Function() action) async {
    if (_isSaving) return false;
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await action();
      return true;
    } catch (error, stackTrace) {
      FirebaseErrorMessage.log(
        error,
        stackTrace,
        area: 'Appointment action failed.',
      );
      _errorMessage = FirebaseErrorMessage.describe(
        error,
        fallback: 'Unable to update appointment. Please try again.',
      );
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

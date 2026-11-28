import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens an appointment time picker and enters [hour]:[minute] (24-hour input
/// value) through the dialog's text-input mode.
Future<void> pickAppointmentTime(
  WidgetTester tester,
  int hour, {
  int minute = 0,
  bool use24Hour = false,
  Key pickerKey = const ValueKey('appointment-time-picker'),
}) async {
  final picker = find.byKey(pickerKey);
  await tester.ensureVisible(picker);
  await tester.pumpAndSettle();
  await tester.tap(picker);
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Switch to text input mode'));
  await tester.pumpAndSettle();
  final dialog = find.byType(TimePickerDialog);
  final fields = find.descendant(of: dialog, matching: find.byType(TextField));
  final shownHour = use24Hour ? hour : (hour % 12 == 0 ? 12 : hour % 12);
  await tester.enterText(fields.at(0), '$shownHour');
  await tester.enterText(fields.at(1), minute.toString().padLeft(2, '0'));
  if (!use24Hour) {
    await tester.tap(find.descendant(of: dialog, matching: find.text(hour < 12 ? 'AM' : 'PM')));
  }
  await tester.tap(find.descendant(of: dialog, matching: find.text('OK')));
  await tester.pumpAndSettle();
}

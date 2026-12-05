import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/admin/screens/admin_portal.dart';
import 'package:mind_mates/features/admin/theme/admin_theme.dart';
import 'package:mind_mates/models/profile_roles.dart';

Future<void> _pumpRail(
  WidgetTester tester, {
  required AccessRole role,
  required bool isSuperAdmin,
  ValueChanged<AdminPortalPage>? onChanged,
}) async {
  tester.view.physicalSize = const Size(1400, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AdminTheme.data,
      home: Scaffold(
        body: SizedBox(
          width: 280,
          height: 2400,
          child: PortalWorkspaceNavigation(
            page: AdminPortalPage.dashboard,
            onChanged: onChanged ?? (_) {},
            accessRole: role,
            isSuperAdmin: isSuperAdmin,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final (role, superAdmin) in [
    (AccessRole.counselor, false),
    (AccessRole.admin, true),
  ]) {
    testWidgets(
      '${superAdmin ? 'the super-administrator' : 'a counselor'} sees Student Requirements',
      (tester) async {
        AdminPortalPage? selected;
        await _pumpRail(
          tester,
          role: role,
          isSuperAdmin: superAdmin,
          onChanged: (page) => selected = page,
        );
        await tester.tap(find.text('Student Requirements'));
        await tester.pumpAndSettle();
        expect(selected, AdminPortalPage.studentRequirements);
      },
    );
  }

  for (final role in [AccessRole.admin, AccessRole.portalStaff]) {
    testWidgets('a non-super ${role.name} never sees Student Requirements', (
      tester,
    ) async {
      await _pumpRail(tester, role: role, isSuperAdmin: false);
      expect(find.text('Student Requirements'), findsNothing);
    });
  }
}

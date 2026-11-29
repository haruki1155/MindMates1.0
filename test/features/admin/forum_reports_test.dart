import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/admin/screens/admin_portal.dart';
import 'package:mind_mates/features/admin/screens/forum_reports_page.dart';
import 'package:mind_mates/features/admin/theme/admin_theme.dart';
import 'package:mind_mates/models/profile_roles.dart';
import 'package:mind_mates/models/secret_chat_model.dart';

Future<void> _pumpRail(WidgetTester tester, AccessRole role) async {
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
            onChanged: (_) {},
            accessRole: role,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final role in [AccessRole.admin, AccessRole.counselor]) {
    testWidgets('${role.name} sees Forum Reports', (tester) async {
      await _pumpRail(tester, role);
      expect(find.text('Forum Reports'), findsOneWidget);
    });
  }

  testWidgets('portal staff without clinical access do not see Forum Reports', (
    tester,
  ) async {
    await _pumpRail(tester, AccessRole.portalStaff);
    expect(find.text('Forum Reports'), findsNothing);
  });

  test('a report summary reads its target, reasons and hidden state', () {
    final item = ForumReportItem.fromJson({
      'targetType': 'comment',
      'targetId': 'c1',
      'preview': 'mean words',
      'reportCount': 3,
      'reasons': ['bullying', 'spam'],
      'status': 'under_review',
    });
    expect(item.targetType, SecretChatReportTarget.comment);
    expect(item.reportCount, 3);
    expect(item.reasons, ['bullying', 'spam']);
    expect(item.isHidden, isTrue);
    expect(ForumReportItem.fromJson(const {}).isHidden, isFalse);
  });
}

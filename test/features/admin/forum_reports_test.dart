import 'package:cloud_functions/cloud_functions.dart';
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

  group('Forum Reports page', () {
    testWidgets('summarizes open reports and lists every item', (tester) async {
      await _pumpPage(tester, _FakeSource(_items()));

      expect(find.text('Open reports'), findsOneWidget);
      expect(_tileValue(tester, 'Open reports'), '3');
      expect(_tileValue(tester, 'Hidden for review'), '1');
      expect(_tileValue(tester, 'Safety concerns'), '1');
      expect(_tileValue(tester, 'Still visible'), '2');
      expect(find.text('Safety concern'), findsOneWidget);
      expect(find.text('Latest note'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Remove'), findsNWidgets(3));
    });

    testWidgets('Remove asks first; Cancel changes nothing', (tester) async {
      final source = _FakeSource(_items());
      await _pumpPage(tester, source);

      await tester.tap(find.widgetWithText(FilledButton, 'Remove').first);
      await tester.pumpAndSettle();
      expect(find.text('Remove this post?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(source.decisions, isEmpty);

      await tester.tap(find.widgetWithText(FilledButton, 'Remove').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Remove').last);
      await tester.pumpAndSettle();
      expect(source.decisions, ['remove:post_p1']);
      expect(find.text('Removed from Secret Chat.'), findsOneWidget);
    });

    testWidgets('Restore applies straight away', (tester) async {
      final source = _FakeSource(_items());
      await _pumpPage(tester, source);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Restore').first);
      await tester.pumpAndSettle();
      expect(source.decisions, ['restore:post_p1']);
    });

    testWidgets('empty and error states', (tester) async {
      await _pumpPage(tester, _FakeSource(const []));
      expect(find.text('No open reports'), findsOneWidget);

      await _pumpPage(tester, _FakeSource(const [], fail: true));
      expect(find.text('Unable to load reports'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    for (final size in [const Size(1280, 900), const Size(360, 780)]) {
      testWidgets('fits ${size.width.toInt()}px wide with large text', (
        tester,
      ) async {
        await _pumpPage(tester, _FakeSource(_items()), size: size, scale: 1.3);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

String _tileValue(WidgetTester tester, String label) {
  final row = find.ancestor(of: find.text(label), matching: find.byType(Row));
  final texts = tester
      .widgetList<Text>(
        find.descendant(of: row.first, matching: find.byType(Text)),
      )
      .map((text) => text.data)
      .toList();
  return texts.first!;
}

Future<void> _pumpPage(
  WidgetTester tester,
  ForumReportsSource source, {
  Size size = const Size(1280, 900),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AdminTheme.data,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: ForumReportsPage(key: UniqueKey(), source: source),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<ForumReportItem> _items() => [
  ForumReportItem.fromJson({
    'targetType': 'post',
    'targetId': 'p1',
    'preview': 'A long post that several students reported for bullying.',
    'reportCount': 3,
    'reasons': ['bullying', 'self_harm_concern'],
    'status': 'under_review',
    'latestDetails': 'Names a classmate.',
  }),
  ForumReportItem.fromJson({
    'targetType': 'comment',
    'targetId': 'c1',
    'preview': 'buy followers here',
    'reportCount': 1,
    'reasons': ['spam'],
    'status': 'open',
  }),
  ForumReportItem.fromJson({
    'targetType': 'post',
    'targetId': 'p2',
    'preview': '',
    'reportCount': 2,
    'reasons': ['other'],
    'status': 'open',
  }),
];

class _FakeSource extends ForumReportsSource {
  _FakeSource(this.items, {this.fail = false});

  final List<ForumReportItem> items;
  final bool fail;
  final decisions = <String>[];

  @override
  Future<List<ForumReportItem>> fetchOpen() async {
    if (fail) {
      throw FirebaseFunctionsException(code: 'unavailable', message: 'x');
    }
    return items;
  }

  @override
  Future<void> moderate(ForumReportItem item, {required bool restore}) async {
    decisions.add(
      '${restore ? 'restore' : 'remove'}:${item.targetType.value}_${item.targetId}',
    );
  }
}

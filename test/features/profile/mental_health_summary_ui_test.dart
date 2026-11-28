import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/core/theme/dark_theme.dart';
import 'package:mind_mates/core/theme/light_theme.dart';
import 'package:mind_mates/features/profile/models/mental_health_summary_presentation.dart';
import 'package:mind_mates/features/profile/screens/mental_health_report_screen.dart';
import 'package:mind_mates/features/profile/theme/mental_health_summary_theme.dart';
import 'package:mind_mates/features/profile/widgets/mental_health_summary_components.dart';
import 'package:mind_mates/models/assessment_explanation_model.dart';
import 'package:mind_mates/models/report_model.dart';
import 'package:mind_mates/models/user_model.dart';
import 'package:mind_mates/providers/report_provider.dart';
import 'package:mind_mates/providers/user_provider.dart';
import 'package:mind_mates/repositories/report_repository.dart';
import 'package:mind_mates/repositories/user_repository.dart';
import 'package:provider/provider.dart';

void main() {
  group('Summary urgency mapping and sorting', () {
    test('maps canonical V4 and legacy statuses to priority tiers', () {
      expect(
        resolveSummaryUrgency('supportMayHelp'),
        SummaryUrgencyLevel.urgent,
      );
      expect(
        resolveSummaryUrgency('someStrain'),
        SummaryUrgencyLevel.attention,
      );
      expect(
        resolveSummaryUrgency('someAreasNeedAttention'),
        SummaryUrgencyLevel.attention,
      );
      expect(
        resolveSummaryUrgency('mostlySupported'),
        SummaryUrgencyLevel.steady,
      );
      expect(
        resolveSummaryUrgency('supported'),
        SummaryUrgencyLevel.supported,
      );
      expect(
        resolveSummaryUrgency('generallySupported'),
        SummaryUrgencyLevel.supported,
      );
      expect(
        resolveSummaryUrgency('moreResponsesNeeded'),
        SummaryUrgencyLevel.neutral,
      );

      expect(resolveSummaryUrgency('At Risk'), SummaryUrgencyLevel.urgent);
      expect(resolveSummaryUrgency('Moderate'), SummaryUrgencyLevel.attention);
      expect(resolveSummaryUrgency('Stable'), SummaryUrgencyLevel.supported);
      expect(resolveSummaryUrgency('Normal'), SummaryUrgencyLevel.supported);
      expect(resolveSummaryUrgency('unknown_value'), SummaryUrgencyLevel.neutral);
    });

    test('sorts domains stably from highest urgency to lowest', () {
      const items = [
        SummaryDomainItem(
          id: 'sleep',
          label: 'Sleep & Rest',
          statusLabel: 'Supported at present',
          urgency: SummaryUrgencyLevel.supported,
        ),
        SummaryDomainItem(
          id: 'social',
          label: 'Social Adjustment',
          statusLabel: 'Mostly supported',
          urgency: SummaryUrgencyLevel.steady,
        ),
        SummaryDomainItem(
          id: 'academic',
          label: 'Academic',
          statusLabel: 'Support may be helpful',
          urgency: SummaryUrgencyLevel.urgent,
        ),
        SummaryDomainItem(
          id: 'financial',
          label: 'Financial',
          statusLabel: 'Some strain indicated',
          urgency: SummaryUrgencyLevel.attention,
        ),
        SummaryDomainItem(
          id: 'emotional',
          label: 'Emotional Well-Being',
          statusLabel: 'Some strain indicated',
          urgency: SummaryUrgencyLevel.attention,
        ),
      ];

      final sorted = sortDomainsByUrgency(items);
      expect(sorted.map((item) => item.id).toList(), [
        'academic',
        'financial',
        'emotional',
        'social',
        'sleep',
      ]);

      final breakdown = SummaryUrgencyBreakdown.fromItems(sorted);
      expect(breakdown.urgentCount, 1);
      expect(breakdown.attentionCount, 2);
      expect(breakdown.steadyCount, 1);
      expect(breakdown.supportedCount, 1);
      expect(breakdown.neutralCount, 0);
      expect(breakdown.priorityCount, 3);
      expect(breakdown.hasMixedUrgency, isTrue);
    });
  });

  group('Mental Health Summary modular UI and cognitive load', () {
    testWidgets(
      'places overview card, action hub, and urgency-sorted accordions in priority order',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 3000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fullResult = V4FullAssessmentResultData.fromAssessment({
          'schemaVersion': 'assessment_record_v4',
          'populationRole': 'student',
          'result': {'profileStatus': 'supportMayHelp'},
          'interpretation': {
            'userSummary': 'Overall summary for student.',
            'overallResponseSummary': 'Responses across five domains.',
            'domainSummaries': [
              {
                'domainId': 'sleepRest',
                'domainLabel': 'Sleep & Rest',
                'status': 'supported',
                'summary': 'Sleep pattern appears supportive.',
                'strengthInsight': 'Consistent rest routine.',
              },
              {
                'domainId': 'financial',
                'domainLabel': 'Financial',
                'status': 'someStrain',
                'summary': 'Financial pressures noticed.',
                'focusInsight': 'Secondary financial detail.',
              },
              {
                'domainId': 'academic',
                'domainLabel': 'Academic',
                'status': 'supportMayHelp',
                'summary': 'Academic load feels heavy.',
                'focusInsight': 'Top academic priority detail.',
                'suggestedAction': 'Meet with an academic advisor.',
              },
              {
                'domainId': 'socialAdjustment',
                'domainLabel': 'Social Adjustment',
                'status': 'mostlySupported',
                'summary': 'Generally connected with peers.',
              },
            ],
            'strengthInsights': ['Rest routine is steady.'],
            'focusInsights': ['Academic workload needs attention.'],
            'suggestedActions': ['Break assignments into smaller blocks.'],
          },
          'itemSnapshot': const [],
          'responses': const [],
        });

        final report = ReportModel.fromJson({
          'id': 'report_sorted',
          'userId': 'user_1',
          'generatedAt': DateTime(2026, 11, 20).toIso8601String(),
          'fullAssessmentStatus': 'supportMayHelp',
          'fullAssessmentSummary': 'Overall summary for student.',
        });

        await tester.pumpWidget(
          _buildSummaryApp(report: report, fullResult: fullResult),
        );
        await tester.pumpAndSettle();

        final overviewTop = tester
            .getRect(find.byKey(const ValueKey('summary-overview-card')))
            .top;
        final actionHubTop = tester
            .getRect(find.byKey(const ValueKey('summary-action-hub-card')))
            .top;
        final domainListTop = tester
            .getRect(find.byKey(const ValueKey('summary-domain-list')))
            .top;
        expect(overviewTop, lessThan(actionHubTop));
        expect(actionHubTop, lessThan(domainListTop));

        final academicTop = tester
            .getRect(
              find.byKey(const ValueKey('summary-domain-accordion-academic')),
            )
            .top;
        final financialTop = tester
            .getRect(
              find.byKey(const ValueKey('summary-domain-accordion-financial')),
            )
            .top;
        final socialTop = tester
            .getRect(
              find.byKey(
                const ValueKey('summary-domain-accordion-socialAdjustment'),
              ),
            )
            .top;
        final sleepTop = tester
            .getRect(
              find.byKey(const ValueKey('summary-domain-accordion-sleepRest')),
            )
            .top;

        expect(academicTop, lessThan(financialTop));
        expect(financialTop, lessThan(socialTop));
        expect(socialTop, lessThan(sleepTop));

        // Only the #1 urgent domain starts expanded; secondary domains stay collapsed.
        expect(find.text('Top academic priority detail.'), findsOneWidget);
        expect(find.text('Secondary financial detail.'), findsNothing);
        expect(find.text('Consistent rest routine.'), findsNothing);
        expect(find.text('Sorted by priority'), findsOneWidget);

        // Expanding a secondary domain reveals its details cleanly.
        await tester.tap(find.text('Financial'));
        await tester.pumpAndSettle();
        expect(find.text('Secondary financial detail.'), findsOneWidget);
      },
    );

    testWidgets(
      'keeps all accordions collapsed initially when all domains are supported',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 2200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fullResult = V4FullAssessmentResultData.fromAssessment({
          'schemaVersion': 'assessment_record_v4',
          'populationRole': 'student',
          'result': {'profileStatus': 'generallySupported'},
          'interpretation': {
            'userSummary': 'Well-being appears steady.',
            'domainSummaries': [
              {
                'domainId': 'sleepRest',
                'domainLabel': 'Sleep & Rest',
                'status': 'supported',
                'summary': 'Sleep pattern appears supportive.',
                'strengthInsight': 'Hidden supported detail.',
              },
            ],
            'strengthInsights': ['Consistent habits.'],
          },
          'itemSnapshot': const [],
          'responses': const [],
        });
        final report = ReportModel.fromJson({
          'id': 'report_supported',
          'userId': 'user_1',
          'generatedAt': DateTime(2026, 11, 20).toIso8601String(),
          'fullAssessmentStatus': 'generallySupported',
        });

        await tester.pumpWidget(
          _buildSummaryApp(report: report, fullResult: fullResult),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sleep pattern appears supportive.'), findsOneWidget);
        expect(find.text('Hidden supported detail.'), findsNothing);
        expect(find.text('Sorted by priority'), findsNothing);
      },
    );

    testWidgets('sorts legacy sector statuses by urgency', (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 2000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final report = ReportModel(
        id: 'legacy_sorted',
        userId: 'user_1',
        generatedAt: DateTime(2026, 11, 20),
        fullAssessmentStatus: 'At Risk',
        fullAssessmentSummary: 'Legacy summary.',
        fullAssessmentDomainStatuses: const {
          'Sleep and Rest': 'Stable',
          'Financial Stress': 'Moderate',
          'Academic Stress': 'At Risk',
        },
      );

      await tester.pumpWidget(_buildSummaryApp(report: report));
      await tester.pumpAndSettle();

      final academicTop = tester.getRect(find.text('Academic Stress')).top;
      final financialTop = tester.getRect(find.text('Financial Stress')).top;
      final sleepTop = tester.getRect(find.text('Sleep and Rest')).top;

      expect(academicTop, lessThan(financialTop));
      expect(financialTop, lessThan(sleepTop));
    });
  });

  group('Theme tokens and narrow-phone accessibility', () {
    testWidgets(
      'applies distinct semantic badge tokens in light and dark themes at 320px and 1.4x scale',
      (tester) async {
        for (final themeData in [LightTheme.theme, DarkTheme.theme]) {
          await tester.binding.setSurfaceSize(const Size(320, 640));
          tester.platformDispatcher.textScaleFactorTestValue = 1.4;
          addTearDown(() {
            tester.binding.setSurfaceSize(null);
            tester.platformDispatcher.clearTextScaleFactorTestValue();
          });

          final fullResult = V4FullAssessmentResultData.fromAssessment({
            'schemaVersion': 'assessment_record_v4',
            'populationRole': 'student',
            'result': {'profileStatus': 'someAreasNeedAttention'},
            'interpretation': {
              'userSummary': 'Readable summary at 1.4x scale.',
              'overallResponseSummary': 'Balanced pattern with one priority.',
              'domainSummaries': [
                {
                  'domainId': 'academic',
                  'domainLabel': 'Academic',
                  'status': 'supportMayHelp',
                  'summary': 'Academic workload summary.',
                  'focusInsight': 'Notice assignment deadlines.',
                },
                {
                  'domainId': 'sleepRest',
                  'domainLabel': 'Sleep & Rest',
                  'status': 'supported',
                  'summary': 'Sleep rest summary.',
                },
              ],
              'suggestedActions': ['Take a short study break.'],
            },
            'itemSnapshot': const [],
            'responses': const [],
          });
          final report = ReportModel.fromJson({
            'id': 'report_theme',
            'userId': 'user_1',
            'generatedAt': DateTime(2026, 11, 20).toIso8601String(),
            'fullAssessmentStatus': 'someAreasNeedAttention',
          });

          await tester.pumpWidget(
            _buildSummaryApp(
              report: report,
              fullResult: fullResult,
              themeData: themeData,
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);

          await tester.scrollUntilVisible(
            find.text('Support may be helpful'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          final urgentBadge = tester.widget<SummaryStatusBadge>(
            find
                .ancestor(
                  of: find.text('Support may be helpful'),
                  matching: find.byType(SummaryStatusBadge),
                )
                .first,
          );
          await tester.scrollUntilVisible(
            find.text('Supported at present'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          final supportedBadge = tester.widget<SummaryStatusBadge>(
            find
                .ancestor(
                  of: find.text('Supported at present'),
                  matching: find.byType(SummaryStatusBadge),
                )
                .first,
          );
          expect(tester.takeException(), isNull);
          expect(urgentBadge.urgency, SummaryUrgencyLevel.urgent);
          expect(supportedBadge.urgency, SummaryUrgencyLevel.supported);

          final context = tester.element(find.byType(MentalHealthReportScreen));
          final summaryTheme = MentalHealthSummaryTheme.of(context);
          expect(
            summaryTheme.statusToken(SummaryUrgencyLevel.urgent).foreground,
            isNot(
              summaryTheme
                  .statusToken(SummaryUrgencyLevel.supported)
                  .foreground,
            ),
          );
        }
      },
    );
  });
}

Widget _buildSummaryApp({
  required ReportModel report,
  V4FullAssessmentResultData? fullResult,
  ThemeData? themeData,
}) {
  final userProvider = UserProvider(_FakeUserRepository())
    ..setUser(const UserModel(id: 'user_1', email: 'user@example.com'));
  final reportProvider = ReportProvider(
    _FakeReportRepository(report, fullResult: fullResult),
  );
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<UserProvider>.value(value: userProvider),
      ChangeNotifierProvider<ReportProvider>.value(value: reportProvider),
    ],
    child: MaterialApp(
      key: ValueKey(themeData?.brightness),
      theme: themeData ?? LightTheme.theme,
      home: const MentalHealthReportScreen(),
    ),
  );
}

class _FakeUserRepository extends UserRepository {
  @override
  Future<UserModel?> fetchUserProfile(String uid) async =>
      UserModel(id: uid, email: 'user@example.com');
}

class _FakeReportRepository extends ReportRepository {
  _FakeReportRepository(this.report, {this.fullResult});

  final ReportModel report;
  final V4FullAssessmentResultData? fullResult;

  @override
  Future<ReportModel?> fetchLatestReport(String userId) async => report;

  @override
  Future<String> generateWeeklyReport(String userId, {DateTime? now}) async =>
      report.id;

  @override
  Future<V4AssessmentResponseReviewData?> fetchLatestV4ResponseReview(
    String userId,
  ) async => null;

  @override
  Future<V4FullAssessmentResultData?> fetchLatestV4FullAssessmentResult(
    String userId,
  ) async => fullResult;
}

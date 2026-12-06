import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:running_track/core/theme/app_theme.dart';
import 'package:running_track/features/activity_detail/domain/activity_detail_models.dart';
import 'package:running_track/features/activity_detail/presentation/widgets/activity_chart.dart';
import 'package:running_track/features/activity_detail/presentation/widgets/activity_route_map.dart';
import 'package:running_track/features/activity_detail/presentation/widgets/why_impact_sheet.dart';
import 'package:running_track/features/home/domain/home_models.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
    'ActivityInteractiveChart memakai RepaintBoundary dan memperbarui activeIndex saat digeser tersinkron dengan peta fallback',
    (WidgetTester tester) async {
      final activeIndex = ValueNotifier<int?>(null);
      addTearDown(activeIndex.dispose);

      const stream = ActivityStream(
        sampleCount: 10,
        timeSec: [0, 30, 60, 90, 120, 150, 180, 210, 240, 270],
        paceSec: [320, 315, 310, 305, 300, 298, 295, 292, 290, 288],
        hr: [135, 140, 145, 149, 152, 156, 159, 162, 165, 168],
        altM: [10, 12, 15, 18, 20, 19, 16, 14, 12, 11],
        lat: [
          -6.200,
          -6.201,
          -6.202,
          -6.203,
          -6.204,
          -6.205,
          -6.206,
          -6.207,
          -6.208,
          -6.209,
        ],
        lng: [
          106.840,
          106.841,
          106.842,
          106.843,
          106.844,
          106.845,
          106.846,
          106.847,
          106.848,
          106.849,
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: Column(
              children: [
                ActivityInteractiveChart(
                  stream: stream,
                  activeIndex: activeIndex,
                  targetPaceMinSec: 300,
                  targetPaceMaxSec: 310,
                  driftAnnotation: const DriftAnnotation(
                    detected: true,
                    kmMark: 0.5,
                    note: 'HR mulai naik',
                  ),
                ),
                ActivityRouteMap(
                  stream: stream,
                  activeIndex: activeIndex,
                  isDark: true,
                  useFallbackPainter: true,
                ),
              ],
            ),
          ),
        ),
      );

      expect(
        find.descendant(
          of: find.byType(ActivityInteractiveChart),
          matching: find.byType(RepaintBoundary),
        ),
        findsNWidgets(2),
      );

      final gestureFinder = find.descendant(
        of: find.byType(ActivityInteractiveChart),
        matching: find.byType(GestureDetector),
      );
      await tester.drag(gestureFinder, const Offset(180, 0));
      await tester.pumpAndSettle();

      expect(activeIndex.value, isNotNull);
      expect(activeIndex.value! >= 0 && activeIndex.value! < 10, isTrue);
    },
  );

  testWidgets('WhyImpactSheet menampilkan headline, summary, dan seluruh faktor pemicu', (
    WidgetTester tester,
  ) async {
    const impact = ImpactAnalysis(
      level: 'berat',
      levelLabel: 'Berat',
      verdict: 'harder',
      verdictLabel: 'Lebih keras',
      headline: 'Intensitas melebihi target Easy',
      summary: 'Waktu di Z4 dan HR drift mendorong beban lebih tinggi dari rencana.',
      recoveryHours: 24,
      isEstimated: false,
      factors: [
        ImpactFactor(
          metric: 'Waktu di Z4+Z5',
          actual: '14 mnt',
          threshold: '< 5 mnt',
          status: 'high',
        ),
        ImpactFactor(
          metric: 'HR Drift',
          actual: '6.2%',
          threshold: '< 5.0%',
          status: 'warn',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: WhyImpactSheet(impact: impact),
        ),
      ),
    );

    expect(find.text('Kenapa Dampak Ini Terjadi?'), findsOneWidget);
    expect(find.text('Intensitas melebihi target Easy'), findsOneWidget);
    expect(find.text('Waktu di Z4+Z5'), findsOneWidget);
    expect(find.text('Aktual: 14 mnt · Target/Ambang: < 5 mnt'), findsOneWidget);
    expect(find.text('HR Drift'), findsOneWidget);
    expect(find.text('HIGH'), findsOneWidget);
    expect(find.text('WARN'), findsOneWidget);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:running_track/core/theme/app_theme.dart';
import 'package:running_track/features/activity_detail/domain/activity_detail_models.dart';
import 'package:running_track/features/activity_detail/presentation/activity_chart_landscape_screen.dart';
import 'package:running_track/features/activity_detail/presentation/widgets/activity_chart.dart';
import 'package:running_track/features/activity_detail/presentation/widgets/activity_route_map.dart';
import 'package:running_track/features/activity_detail/presentation/widgets/chart_series.dart';
import 'package:running_track/features/activity_detail/presentation/widgets/lap_table_card.dart';
import 'package:running_track/features/activity_detail/presentation/widgets/technical_details_section.dart';
import 'package:running_track/features/activity_detail/presentation/widgets/why_impact_sheet.dart';
import 'package:running_track/features/home/domain/home_models.dart';

ActivityStream _buildDenseStream({
  required int totalSec,
  required int stepSec,
  bool includeHr = true,
}) {
  final n = (totalSec ~/ stepSec) + 1;
  return ActivityStream(
    sampleCount: n,
    timeSec: List.generate(n, (i) => i * stepSec),
    paceSec: List.generate(n, (i) => 300.0 + (i % 7) * 4),
    hr: includeHr
        ? List.generate(n, (i) => 142.0 + (i * 25 / n))
        : const [],
    altM: List.generate(n, (i) => 12.0 + (i % 10)),
    lat: List.generate(n, (i) => -6.200 - i * 0.0001),
    lng: List.generate(n, (i) => 106.840 + i * 0.0001),
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('ChartSeriesData adaptive bucketing', () {
    test('lari < 15 menit menggunakan bucket 30 detik dan menjaga pemetaan index asli', () {
      final stream = _buildDenseStream(totalSec: 600, stepSec: 5); // 121 titik
      final series = ChartSeriesData.fromStream(stream, adaptiveBucket: true);

      expect(series.bucketSeconds, 30);
      expect(series.count, 21); // 0..20
      expect(series.sourceIndices.length, 21);
      expect(series.sourceIndices.first >= 0, isTrue);
      expect(series.sourceIndices.last < 121, isTrue);

      final mapped = series.bucketIndexForSource(series.sourceIndices[5]);
      expect(mapped, 5);
    });

    test('lari >= 15 menit menggunakan bucket 60 detik dan mengurangi noise titik', () {
      final stream = _buildDenseStream(totalSec: 1800, stepSec: 10); // 181 titik
      final adaptive = ChartSeriesData.fromStream(stream, adaptiveBucket: true);
      final raw = ChartSeriesData.fromStream(stream, adaptiveBucket: false);

      expect(adaptive.bucketSeconds, 60);
      expect(adaptive.count, 31);
      expect(raw.bucketSeconds, isNull);
      expect(raw.count, 181);
    });
  });

  testWidgets(
    'ActivityInteractiveChart merender 3 panel terpisah, tombol expand hanya pada Pace & HR, dan drag memperbarui activeIndex',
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
            body: SingleChildScrollView(
              child: Column(
                children: [
                  ActivityRouteMap(
                    stream: stream,
                    activeIndex: activeIndex,
                    isDark: true,
                    useFallbackPainter: true,
                  ),
                  ActivityInteractiveChart(
                    stream: stream,
                    activeIndex: activeIndex,
                    activityTitle: '6 Des · Easy Run',
                    avgPaceSec: 298,
                    avgHr: 154,
                    maxHr: 168,
                    elevGainM: 12,
                    hrDriftPct: 3.0,
                    targetPaceMinSec: 300,
                    targetPaceMaxSec: 310,
                    driftAnnotation: const DriftAnnotation(
                      detected: true,
                      kmMark: 0.5,
                      note: 'HR naik 3% setelah menit 10',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('PACE'), findsOneWidget);
      expect(find.text('DETAK JANTUNG'), findsOneWidget);
      expect(find.text('ELEVASI'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ActivityInteractiveChart),
          matching: find.byIcon(Icons.open_in_full_rounded),
        ),
        findsNWidgets(2),
      );
      expect(
        find.descendant(
          of: find.byType(ActivityInteractiveChart),
          matching: find.byType(RepaintBoundary),
        ),
        findsNWidgets(6),
      );

      final firstChartGesture = find
          .descendant(
            of: find.byType(ActivityInteractiveChart),
            matching: find.byWidgetPredicate(
              (w) => w is GestureDetector && w.onHorizontalDragUpdate != null,
            ),
          )
          .first;
      await tester.drag(firstChartGesture, const Offset(160, 0));
      await tester.pumpAndSettle();

      expect(activeIndex.value, isNotNull);
      expect(activeIndex.value! >= 0 && activeIndex.value! < 10, isTrue);
    },
  );

  testWidgets(
    'Tombol expand membuka ActivityChartLandscapeScreen dengan toggle Gabung/Pisah dan scrub detail',
    (WidgetTester tester) async {
      final activeIndex = ValueNotifier<int?>(null);
      addTearDown(activeIndex.dispose);

      final stream = _buildDenseStream(totalSec: 1800, stepSec: 15);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ActivityInteractiveChart(
                stream: stream,
                activeIndex: activeIndex,
                activityTitle: '6 Des · Tempo',
                avgPaceSec: 310,
                avgHr: 158,
                maxHr: 174,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.open_in_full_rounded).first);
      await tester.pumpAndSettle();

      expect(find.byType(ActivityChartLandscapeScreen), findsOneWidget);
      expect(find.text('Gabung'), findsOneWidget);
      expect(find.text('Pisah'), findsOneWidget);
      expect(find.text('6 Des · Tempo'), findsOneWidget);

      // Mode Gabung: 1 canvas interaktif (2 RepaintBoundary)
      expect(
        find.descendant(
          of: find.byType(ActivityChartLandscapeScreen),
          matching: find.byType(RepaintBoundary),
        ),
        findsNWidgets(2),
      );

      // Beralih ke mode Pisah: 2 panel Pace & HR terpisah (4 RepaintBoundary)
      await tester.tap(find.text('Pisah'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(ActivityChartLandscapeScreen),
          matching: find.byType(RepaintBoundary),
        ),
        findsNWidgets(4),
      );

      // Scrub pada grafik landscape memunculkan readout HUD
      final landscapeCanvas = find
          .descendant(
            of: find.byType(ActivityChartLandscapeScreen),
            matching: find.byWidgetPredicate(
              (w) => w is GestureDetector && w.onHorizontalDragUpdate != null,
            ),
          )
          .first;
      await tester.drag(landscapeCanvas, const Offset(120, 0));
      await tester.pumpAndSettle();

      expect(find.textContaining('bpm'), findsAtLeastNWidgets(1));

      // Tutup kembali ke halaman detail portrait
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.byType(ActivityChartLandscapeScreen), findsNothing);
    },
  );

  testWidgets('LapTableCard menampilkan 5 lap awal dan dapat diperluas untuk sisa lap', (
    WidgetTester tester,
  ) async {
    final laps = List.generate(
      7,
      (i) => ActivityLap(
        id: 'lap-$i',
        lapIndex: i + 1,
        distanceM: 1000,
        durationSec: 300 + i * 2,
        avgPaceSec: 300 + i * 2,
        avgHr: 150 + i,
        elevGainM: 3,
        avgCadence: 174,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(body: LapTableCard(laps: laps)),
      ),
    );

    expect(find.text('2 lap'), findsOneWidget);
    expect(find.text('7'), findsNothing);

    await tester.tap(find.text('2 lap'));
    await tester.pumpAndSettle();

    expect(find.text('7'), findsOneWidget);
    expect(find.text('Lipat kembali'), findsOneWidget);
  });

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

  testWidgets('ActivityInteractiveChart mode Strength hanya menampilkan grafik DETAK JANTUNG tanpa PACE dan ELEVASI', (
    WidgetTester tester,
  ) async {
    final activeIndex = ValueNotifier<int?>(null);
    addTearDown(activeIndex.dispose);

    final stream = _buildDenseStream(totalSec: 1200, stepSec: 30);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ActivityInteractiveChart(
              stream: stream,
              activeIndex: activeIndex,
              isStrength: true,
              avgHr: 124,
              maxHr: 148,
            ),
          ),
        ),
      ),
    );

    expect(find.text('DETAK JANTUNG'), findsOneWidget);
    expect(find.text('PACE'), findsNothing);
    expect(find.text('ELEVASI'), findsNothing);
    expect(find.byIcon(Icons.open_in_full_rounded), findsNothing);
  });

  testWidgets('TechnicalDetailsSection mode Strength menampilkan 5 metrik HR & durasi serta 2 istilah', (
    WidgetTester tester,
  ) async {
    final detail = ActivityDetail(
      id: 'act-str-1',
      sportType: 'Strength',
      title: 'Strength A',
      startedAt: DateTime(2026, 12, 20, 7, 0),
      distanceM: 0,
      elapsedSec: 2520,
      movingSec: 2400,
      avgHr: 122,
      maxHr: 146,
      hrtss: 38,
      isEstimated: false,
      pbBadges: const [],
      laps: const [],
      gears: const [],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: TechnicalDetailsSection(detail: detail),
          ),
        ),
      ),
    );

    expect(find.text('Detail teknis · 5 metrik'), findsOneWidget);
    expect(find.text('Penjelasan · 2 istilah'), findsOneWidget);

    await tester.tap(find.text('Detail teknis · 5 metrik'));
    await tester.pumpAndSettle();

    expect(find.text('Durasi Aktif'), findsOneWidget);
    expect(find.text('Total Waktu'), findsOneWidget);
    expect(find.text('HR Rata-rata'), findsOneWidget);
    expect(find.text('HR Maks'), findsOneWidget);
    expect(find.text('hrTSS'), findsOneWidget);
    expect(find.text('GAP'), findsNothing);
    expect(find.text('NGP'), findsNothing);
    expect(find.text('Avg Cadence'), findsNothing);
  });
}

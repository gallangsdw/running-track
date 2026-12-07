import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:running_track/core/database/app_database.dart';
import 'package:running_track/core/theme/app_theme.dart';
import 'package:running_track/features/performance/data/performance_repository.dart';
import 'package:running_track/features/performance/domain/performance_models.dart';
import 'package:running_track/features/performance/performance_screen.dart';
import 'package:running_track/features/performance/presentation/performance_controller.dart';

class _StubPerformanceController extends PerformanceController {
  _StubPerformanceController({required super.repository})
      : super(autoLoad: false) {
    state = PerformanceState(
      range: '3m',
      overview: PerformanceOverview(
        range: '3m',
        startDate: '2026-09-01',
        endDate: '2026-12-07',
        current: const PmcCurrentSummary(
          ctl: 46.2,
          atl: 50.1,
          tsb: -3.9,
          formStatus: 'optimal',
          formLabel: 'Optimal',
        ),
        pmcSeries: const [
          PmcPoint(date: '2026-12-05', dailyLoad: 40, ctl: 45, atl: 48, tsb: -3),
          PmcPoint(date: '2026-12-06', dailyLoad: 55, ctl: 45.8, atl: 49.5, tsb: -3.7),
          PmcPoint(date: '2026-12-07', dailyLoad: 42, ctl: 46.2, atl: 50.1, tsb: -3.9),
        ],
        weeklyVolume: const [
          WeeklyVolumeItem(
            weekStart: '2026-11-30',
            distanceM: 32000,
            durationSec: 10800,
            load: 180,
            runCount: 4,
          ),
        ],
        weeklyZones: const [
          WeeklyZoneItem(
            weekStart: '2026-11-30',
            z1: 1200,
            z2: 6000,
            z3: 2400,
            z4: 900,
            z5: 300,
          ),
        ],
        efficiencyTrend: const [
          EfficiencyPoint(
            activityId: 'a1',
            date: '2026-11-20',
            efficiencyFactor: 1.32,
          ),
          EfficiencyPoint(
            activityId: 'a2',
            date: '2026-12-05',
            efficiencyFactor: 1.38,
          ),
        ],
      ),
      personalBests: [
        PersonalBestItem(
          distanceBucket: '5k',
          label: '5K',
          targetDistanceM: 5000,
          elapsedSec: 1320,
          paceSecPerKm: 264,
          achievedAt: DateTime.utc(2026, 11, 15),
          activityId: 'a-pb-5k',
        ),
      ],
      isInitialLoading: false,
    );
  }

  String? requestedRange;

  @override
  Future<void> setRange(String nextRange) async {
    requestedRange = nextRange;
    state = state.copyWith(range: nextRange);
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
      'PerformanceScreen merender filter 4M/3B/6B/1T, kurva CTL/ATL/TSB, volume, zona, EF, dan PB',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final controller = _StubPerformanceController(
      repository: PerformanceRepository(dio: Dio(), database: db),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          performanceControllerProvider.overrideWith((ref) => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const PerformanceScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('4M'), findsOneWidget);
    expect(find.text('3B'), findsOneWidget);
    expect(find.text('6B'), findsOneWidget);
    expect(find.text('1T'), findsOneWidget);

    expect(find.text('KURVA KEBUGARAN (CTL / ATL / TSB)'), findsOneWidget);
    expect(find.text('46.2'), findsOneWidget);
    expect(find.text('50.1'), findsOneWidget);
    expect(find.text('-3.9'), findsOneWidget);
    expect(find.text('Optimal'), findsOneWidget);

    expect(find.text('VOLUME MINGGUAN'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('DISTRIBUSI INTENSITAS 5 ZONA MINGGUAN'),
      300,
    );
    expect(find.text('DISTRIBUSI INTENSITAS 5 ZONA MINGGUAN'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('PACE PADA HR SAMA (EFFICIENCY FACTOR)'),
      300,
    );
    expect(find.text('PACE PADA HR SAMA (EFFICIENCY FACTOR)'), findsOneWidget);
    expect(find.text('EF terkini 1.38'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('REKOR PERSONAL BEST (PB)'), 300);
    expect(find.text('REKOR PERSONAL BEST (PB)'), findsOneWidget);
    expect(find.text('22:00'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('6B'), -300);
    await tester.tap(find.text('6B'));
    await tester.pump();
    expect(controller.requestedRange, '6m');
  });
}

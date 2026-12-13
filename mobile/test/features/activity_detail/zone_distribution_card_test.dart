import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:running_track/core/theme/app_theme.dart';
import 'package:running_track/features/activity_detail/domain/activity_detail_models.dart';
import 'package:running_track/features/activity_detail/presentation/widgets/zone_distribution_card.dart';

ZoneBoundaries _sampleSevenHrZoneBoundaries() {
  return ZoneBoundaries.fromJson({
    'model': 'hr_zones',
    'hrMethod': 'friel_lthr',
    'lthr': 170,
    'thresholdPaceSec': 300,
    'hrZones': [
      {'zone': 'z1', 'label': 'Z1 Recovery', 'minHr': 0, 'maxHr': 144},
      {'zone': 'z2', 'label': 'Z2 Aerobic', 'minHr': 145, 'maxHr': 152},
      {'zone': 'z3', 'label': 'Z3 Tempo', 'minHr': 153, 'maxHr': 160},
      {'zone': 'z4', 'label': 'Z4 Sub-Threshold', 'minHr': 161, 'maxHr': 169},
      {'zone': 'z5a', 'label': 'Z5a Super-Threshold', 'minHr': 170, 'maxHr': 174},
      {'zone': 'z5b', 'label': 'Z5b VO2 Max', 'minHr': 175, 'maxHr': 180},
      {'zone': 'z5c', 'label': 'Z5c Anaerobic', 'minHr': 181, 'maxHr': null},
    ],
    'paceZones': [
      {
        'zone': 'z1',
        'label': 'Z1 Recovery',
        'minPaceSecPerKm': 375,
        'maxPaceSecPerKm': null,
      },
      {
        'zone': 'z2',
        'label': 'Z2 Aerobic',
        'minPaceSecPerKm': 330,
        'maxPaceSecPerKm': 375,
      },
      {
        'zone': 'z3',
        'label': 'Z3 Tempo',
        'minPaceSecPerKm': 310,
        'maxPaceSecPerKm': 330,
      },
      {
        'zone': 'z4',
        'label': 'Z4 Threshold',
        'minPaceSecPerKm': 290,
        'maxPaceSecPerKm': 310,
      },
      {
        'zone': 'z5',
        'label': 'Z5 VO2max',
        'minPaceSecPerKm': null,
        'maxPaceSecPerKm': 290,
      },
    ],
  });
}

ZoneBoundaries _sampleHrZoneBoundaries() {
  return ZoneBoundaries.fromJson({
    'model': 'hr_zones',
    'hrMethod': 'friel_lthr',
    'lthr': 170,
    'thresholdPaceSec': 300,
    'hrZones': [
      {'zone': 'z1', 'label': 'Z1 Recovery', 'minHr': 0, 'maxHr': 144},
      {'zone': 'z2', 'label': 'Z2 Aerobic', 'minHr': 145, 'maxHr': 152},
      {'zone': 'z3', 'label': 'Z3 Tempo', 'minHr': 153, 'maxHr': 161},
      {'zone': 'z4', 'label': 'Z4 Threshold', 'minHr': 162, 'maxHr': 169},
      {'zone': 'z5', 'label': 'Z5 VO2max', 'minHr': 170, 'maxHr': null},
    ],
    'paceZones': [
      {
        'zone': 'z1',
        'label': 'Z1 Recovery',
        'minPaceSecPerKm': 375,
        'maxPaceSecPerKm': null,
      },
      {
        'zone': 'z2',
        'label': 'Z2 Aerobic',
        'minPaceSecPerKm': 330,
        'maxPaceSecPerKm': 375,
      },
      {
        'zone': 'z3',
        'label': 'Z3 Tempo',
        'minPaceSecPerKm': 310,
        'maxPaceSecPerKm': 330,
      },
      {
        'zone': 'z4',
        'label': 'Z4 Threshold',
        'minPaceSecPerKm': 290,
        'maxPaceSecPerKm': 310,
      },
      {
        'zone': 'z5',
        'label': 'Z5 VO2max',
        'minPaceSecPerKm': null,
        'maxPaceSecPerKm': 290,
      },
    ],
  });
}

Map<String, dynamic> _baseActivityJson() {
  return {
    'id': 'act-1',
    'title': 'Easy Run 5K',
    'startedAt': '2026-12-07T06:00:00.000Z',
    'distanceM': 5000,
    'elapsedSec': 1800,
    'movingSec': 1800,
    'isEstimated': false,
    'zoneSeconds': {
      'z1': 125,
      'z2': 900,
      'z3': 450,
      'z4': 225,
      'z5': 100,
    },
  };
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('ActivityDetail.fromJson zoneBoundaries', () {
    test('mem-parse zoneBoundaries ketika tersedia', () {
      final json = _baseActivityJson()
        ..['zoneBoundaries'] = {
          'model': 'hr_zones',
          'hrMethod': 'friel_lthr',
          'lthr': 170,
          'thresholdPaceSec': 300,
          'hrZones': [
            {'zone': 'z1', 'label': 'Z1 Recovery', 'minHr': 0, 'maxHr': 144},
            {'zone': 'z5', 'label': 'Z5 VO2max', 'minHr': 170, 'maxHr': null},
          ],
          'paceZones': [
            {
              'zone': 'z1',
              'label': 'Z1 Recovery',
              'minPaceSecPerKm': 375,
              'maxPaceSecPerKm': null,
            },
          ],
        };

      final detail = ActivityDetail.fromJson(json);

      expect(detail.zoneBoundaries, isNotNull);
      expect(detail.zoneBoundaries!.model, 'hr_zones');
      expect(detail.zoneBoundaries!.hrMethod, 'friel_lthr');
      expect(detail.zoneBoundaries!.lthr, 170);
      expect(detail.zoneBoundaries!.thresholdPaceSec, 300);
      expect(detail.zoneBoundaries!.hrZoneFor('z1')?.maxHr, 144);
      expect(detail.zoneBoundaries!.hrZoneFor('z5')?.maxHr, isNull);
      expect(detail.zoneBoundaries!.paceZoneFor('z1')?.minPaceSecPerKm, 375);
    });

    test('tetap null-safe ketika zoneBoundaries tidak ada atau null', () {
      final withoutKey = ActivityDetail.fromJson(_baseActivityJson());
      final withNull = ActivityDetail.fromJson(
        _baseActivityJson()..['zoneBoundaries'] = null,
      );

      expect(withoutKey.zoneBoundaries, isNull);
      expect(withNull.zoneBoundaries, isNull);
    });

    test('ZoneSeconds mem-parse z5a/z5b/z5c secara opsional dan null-safe', () {
      final legacy = ZoneSeconds.fromJson({
        'z1': 100,
        'z2': 200,
        'z3': 300,
        'z4': 200,
        'z5': 100,
      });
      expect(legacy.z5a, isNull);
      expect(legacy.z5b, isNull);
      expect(legacy.z5c, isNull);
      expect(legacy.secondsFor('z5a'), 0);

      final friel7 = ZoneSeconds.fromJson({
        'z1': 100,
        'z2': 200,
        'z3': 300,
        'z4': 200,
        'z5': 180,
        'z5a': 90,
        'z5b': 60,
        'z5c': 30,
      });
      expect(friel7.z5a, 90);
      expect(friel7.z5b, 60);
      expect(friel7.z5c, 30);
      expect(friel7.secondsFor('z5a'), 90);
      expect(friel7.secondsFor('z5b'), 60);
      expect(friel7.secondsFor('z5c'), 30);
      expect(friel7.total, 980);

      expect(_sampleSevenHrZoneBoundaries().hasSevenHrZones, isTrue);
      expect(_sampleHrZoneBoundaries().hasSevenHrZones, isFalse);
    });
  });

  group('ZoneDistributionCard & ZoneDistributionSheet', () {
    testWidgets(
      'tap card mode HR menampilkan sheet Berbasis HR (% LTHR), rentang bpm, durasi mm:ss, dan tombol Atur zona',
      (tester) async {
        var configuredTapped = false;
        const zones = ZoneSeconds(
          z1: 125,
          z2: 900,
          z3: 450,
          z4: 225,
          z5: 100,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: ZoneDistributionCard(
                  zoneSeconds: zones,
                  isEstimated: false,
                  zoneBoundaries: _sampleHrZoneBoundaries(),
                  onConfigureZones: () => configuredTapped = true,
                ),
              ),
            ),
          ),
        );

        expect(find.text('Ketuk untuk detail'), findsOneWidget);
        await tester.tap(find.byType(ZoneDistributionCard));
        await tester.pumpAndSettle();

        expect(find.text('Detail Distribusi 5 Zona'), findsOneWidget);
        expect(find.text('Berbasis HR (% LTHR)'), findsOneWidget);
        expect(find.text('LTHR 170 bpm'), findsOneWidget);

        expect(find.text('Z1 · Pemulihan'), findsOneWidget);
        expect(find.text('Z2 · Aerobik'), findsOneWidget);
        expect(find.text('Z3 · Tempo'), findsOneWidget);
        expect(find.text('Z4 · Threshold'), findsOneWidget);
        expect(find.text('Z5 · VO2 Max'), findsOneWidget);

        expect(find.text('≤ 144 bpm'), findsOneWidget);
        expect(find.text('145–152 bpm'), findsOneWidget);
        expect(find.text('153–161 bpm'), findsOneWidget);
        expect(find.text('162–169 bpm'), findsOneWidget);
        expect(find.text('≥ 170 bpm'), findsOneWidget);

        expect(find.text('2:05'), findsOneWidget);
        expect(find.text('15:00'), findsOneWidget);
        expect(find.text('50%'), findsOneWidget);

        await tester.ensureVisible(find.text('Atur zona'));
        await tester.tap(find.text('Atur zona'));
        await tester.pumpAndSettle();

        expect(configuredTapped, isTrue);
        expect(find.text('Detail Distribusi 5 Zona'), findsNothing);
      },
    );

    testWidgets(
      'tap card saat isEstimated true menampilkan Perkiraan (Pace) dan rentang /km',
      (tester) async {
        const zones = ZoneSeconds(
          z1: 60,
          z2: 600,
          z3: 240,
          z4: 60,
          z5: 40,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: ZoneDistributionCard(
                  zoneSeconds: zones,
                  isEstimated: true,
                  zoneBoundaries: _sampleHrZoneBoundaries(),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byType(ZoneDistributionCard));
        await tester.pumpAndSettle();

        expect(find.text('Detail Distribusi 5 Zona'), findsOneWidget);
        expect(find.text('Perkiraan (Pace)'), findsNWidgets(2));
        expect(find.text('≥ 6:15 /km'), findsOneWidget);
        expect(find.text('5:30–6:15 /km'), findsOneWidget);
        expect(find.text('5:10–5:30 /km'), findsOneWidget);
        expect(find.text('4:50–5:10 /km'), findsOneWidget);
        expect(find.text('≤ 4:50 /km'), findsOneWidget);
        expect(find.textContaining('bpm'), findsNothing);
      },
    );

    testWidgets(
      'tap card dengan zoneBoundaries null membuka sheet dengan aman tanpa rentang personal',
      (tester) async {
        const zones = ZoneSeconds(
          z1: 120,
          z2: 480,
          z3: 300,
          z4: 60,
          z5: 40,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(16),
                child: ZoneDistributionCard(
                  zoneSeconds: zones,
                  isEstimated: false,
                  zoneBoundaries: null,
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byType(ZoneDistributionCard));
        await tester.pumpAndSettle();

        expect(find.text('Detail Distribusi 5 Zona'), findsOneWidget);
        expect(find.text('Z1 · Pemulihan'), findsOneWidget);
        expect(find.text('2:00'), findsOneWidget);
        expect(find.text('48%'), findsOneWidget);
        expect(find.textContaining('bpm'), findsNothing);
        expect(find.textContaining('/km'), findsNothing);
      },
    );

    testWidgets(
      'tap card mode HR 7 zona Friel merender 7 baris (Z1-Z4, Z5a-Z5c) sementara bar card tetap 5 segmen',
      (tester) async {
        const zones = ZoneSeconds(
          z1: 120,
          z2: 600,
          z3: 300,
          z4: 180,
          z5: 180,
          z5a: 90,
          z5b: 60,
          z5c: 30,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: ZoneDistributionCard(
                  zoneSeconds: zones,
                  isEstimated: false,
                  zoneBoundaries: _sampleSevenHrZoneBoundaries(),
                ),
              ),
            ),
          ),
        );

        // Bar 1 baris tetap menampilkan Z1..Z5
        expect(find.textContaining('Z5 '), findsOneWidget);
        expect(find.textContaining('Z5a'), findsNothing);

        await tester.tap(find.byType(ZoneDistributionCard));
        await tester.pumpAndSettle();

        expect(find.text('Detail Distribusi 7 Zona'), findsOneWidget);
        expect(find.text('Berbasis HR (% LTHR)'), findsOneWidget);
        expect(find.text('Z1 · Pemulihan'), findsOneWidget);
        expect(find.text('Z2 · Aerobik'), findsOneWidget);
        expect(find.text('Z3 · Tempo'), findsOneWidget);
        expect(find.text('Z4 · Sub-Threshold'), findsOneWidget);
        expect(find.text('Z5a · Super-Threshold'), findsOneWidget);
        expect(find.text('Z5b · VO2 Max'), findsOneWidget);
        expect(find.text('Z5c · Anaerobik'), findsOneWidget);

        expect(find.text('170–174 bpm'), findsOneWidget);
        expect(find.text('175–180 bpm'), findsOneWidget);
        expect(find.text('≥ 181 bpm'), findsOneWidget);
        expect(find.text('1:30'), findsOneWidget);
        expect(find.text('1:00'), findsOneWidget);
        expect(find.text('0:30'), findsOneWidget);
      },
    );

    testWidgets(
      'saat isEstimated true meskipun zoneBoundaries 7 zona tersedia, sheet tetap merender 5 baris pace (/km)',
      (tester) async {
        const zones = ZoneSeconds(
          z1: 100,
          z2: 500,
          z3: 200,
          z4: 100,
          z5: 100,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: ZoneDistributionCard(
                  zoneSeconds: zones,
                  isEstimated: true,
                  zoneBoundaries: _sampleSevenHrZoneBoundaries(),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byType(ZoneDistributionCard));
        await tester.pumpAndSettle();

        expect(find.text('Detail Distribusi 5 Zona'), findsOneWidget);
        expect(find.text('Perkiraan (Pace)'), findsNWidgets(2));
        expect(find.text('Z5 · VO2 Max'), findsOneWidget);
        expect(find.text('Z5a · Super-Threshold'), findsNothing);
        expect(find.text('≤ 4:50 /km'), findsOneWidget);
      },
    );
  });
}

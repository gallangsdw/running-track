import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:running_track/core/theme/app_theme.dart';
import 'package:running_track/core/theme/app_tokens.dart';
import 'package:running_track/features/home/domain/home_models.dart';
import 'package:running_track/features/home/presentation/widgets/status_tiles_grid.dart';

HomeTiles _sampleTiles() {
  return const HomeTiles(
    recoveryHours: 18,
    readiness: HomeReadinessTile(
      score: 72,
      status: 'cukup',
      statusLabel: 'Cukup',
    ),
    trainingLoad: HomeTrainingLoadTile(
      todayLoad: 48,
      atl: 52.4,
      ctl: 47.9,
      tsb: -4.5,
    ),
    sleepScore: 82,
  );
}

HomeTileDetails _sampleTileDetails() {
  return const HomeTileDetails(
    recovery: RecoveryTileDetail(
      baseHours: 22.4,
      hoursElapsed: 4.2,
      latestActivityId: 'act-1',
      latestActivityTitle: 'Threshold 10.2 km',
      latestLoad: 78,
      z4PlusZ5Min: 24.5,
      hrDriftPct: 6.2,
      sleepModifierPct: -10,
      insight:
          'Tubuh masih dalam fase pemulihan (±18 jam). Prioritaskan lari pemulihan Z1–Z2 atau istirahat aktif.',
    ),
    readiness: ReadinessTileDetail(
      score: 72,
      status: 'cukup',
      tsb: -4.5,
      tsbScore: 42.8,
      sleepScore: 82,
      rhrToday: 52,
      rhrBaseline14d: 51,
      rhrDelta: 1,
      rhrScore: 79,
      weightsUsed: ReadinessWeights(tsb: 40, sleep: 30, rhr: 30),
      redistributed: true,
      insight:
          'Kesiapan cukup. Pertahankan intensitas aerobik (Z2–Z3) dan hindari lonjakan beban berlebih hari ini.',
    ),
    trainingLoad: TrainingLoadTileDetail(
      todayLoad: 48,
      atl: 52.4,
      ctl: 47.9,
      tsb: -4.5,
      loadRatio: 0.92,
      formStatus: 'optimal',
      insight:
          'Beban hari ini (48) seimbang dengan rata-rata 7 hari (ATL 52), menjaga ritme latihan tetap stabil.',
    ),
    sleep: SleepTileDetail(
      score: 82,
      sleepSec: 26700,
      date: '2026-12-13',
      source: 'intervals_icu',
      recoveryEffectLabel: 'Mempercepat pulih (-10%)',
      insight:
          'Kualitas tidur sangat baik (82). Membantu mempercepat pemulihan (-10% sisa jam pulih) dan menjaga kesiapan.',
    ),
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('StatusTilesGrid merender warna solid & teks putih di Dark & Light mode beserta ikon info',
      (tester) async {
    for (final theme in [AppTheme.dark(), AppTheme.light()]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: StatusTilesGrid(
                tiles: _sampleTiles(),
                tileDetails: _sampleTileDetails(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Recovery time'), findsOneWidget);
      expect(find.text('18 jam'), findsOneWidget);
      expect(find.text('Readiness'), findsOneWidget);
      expect(find.text('Cukup'), findsOneWidget);
      expect(find.text('Training load'), findsOneWidget);
      expect(find.text('48 / 52'), findsOneWidget);
      expect(find.text('Sleep score'), findsOneWidget);
      expect(find.text('82'), findsOneWidget);
      expect(find.byIcon(Icons.info_outline_rounded), findsNWidgets(4));
      expect(find.byIcon(Icons.battery_charging_full_rounded), findsOneWidget);
      expect(find.byIcon(Icons.bolt_rounded), findsOneWidget);
      expect(find.byIcon(Icons.local_fire_department_rounded), findsOneWidget);
      expect(find.byIcon(Icons.bedtime_rounded), findsOneWidget);

      final inkWidgets = tester.widgetList<Ink>(find.byType(Ink)).toList();
      expect(inkWidgets.length, 4);
      final expectedGradients = [
        [const Color(0xFF2563EB), const Color(0xFF1E3A8A)], // Recovery 18 jam
        [const Color(0xFFB45309), const Color(0xFF78350F)], // Readiness cukup
        [const Color(0xFF7C3AED), const Color(0xFF4C1D95)], // Training load
        [const Color(0xFF0369A1), const Color(0xFF0C4A6E)], // Sleep score
      ];
      for (var i = 0; i < inkWidgets.length; i++) {
        final dec = inkWidgets[i].decoration as BoxDecoration;
        expect(dec.color, isNull);
        final gradient = dec.gradient as LinearGradient;
        expect(gradient.colors, expectedGradients[i]);
        final border = dec.border as Border;
        expect(border.top.color, Colors.white.withValues(alpha: 0.18));
      }

      for (final valueText in ['18 jam', 'Cukup', '48 / 52', '82']) {
        final text = tester.widget<Text>(find.text(valueText));
        expect(text.style?.color, Colors.white);
      }

      for (final labelText in [
        'Recovery time',
        'Readiness',
        'Training load',
        'Sleep score',
      ]) {
        final text = tester.widget<Text>(find.text(labelText));
        expect(text.style?.color, Colors.white.withValues(alpha: 0.88));
      }

      for (final icon in tester
          .widgetList<Icon>(find.byIcon(Icons.info_outline_rounded))) {
        expect(icon.color, Colors.white.withValues(alpha: 0.88));
      }
    }
  });

  testWidgets('StatusTilesGrid memetakan warna gradasi sesuai status Recovery & Readiness',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: StatusTilesGrid(
              tiles: HomeTiles(
                recoveryHours: 0,
                readiness: HomeReadinessTile(
                  score: 88,
                  status: 'optimal',
                  statusLabel: 'Optimal',
                ),
                trainingLoad: HomeTrainingLoadTile(
                  todayLoad: 48,
                  atl: 52.4,
                  ctl: 47.9,
                  tsb: -4.5,
                ),
                sleepScore: null,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    var inks = tester.widgetList<Ink>(find.byType(Ink)).toList();
    expect(
      ((inks[0].decoration as BoxDecoration).gradient as LinearGradient).colors,
      [const Color(0xFF15803D), const Color(0xFF0F5132)],
    );
    expect(
      ((inks[1].decoration as BoxDecoration).gradient as LinearGradient).colors,
      [const Color(0xFF15803D), const Color(0xFF0F5132)],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: StatusTilesGrid(
              tiles: HomeTiles(
                recoveryHours: 28,
                readiness: HomeReadinessTile(
                  score: 35,
                  status: 'perlu_pulih',
                  statusLabel: 'Perlu pulih',
                ),
                trainingLoad: HomeTrainingLoadTile(
                  todayLoad: 48,
                  atl: 52.4,
                  ctl: 47.9,
                  tsb: -4.5,
                ),
                sleepScore: null,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    inks = tester.widgetList<Ink>(find.byType(Ink)).toList();
    expect(
      ((inks[0].decoration as BoxDecoration).gradient as LinearGradient).colors,
      [const Color(0xFFC2410C), const Color(0xFF7C2D12)],
    );
    expect(
      ((inks[1].decoration as BoxDecoration).gradient as LinearGradient).colors,
      [const Color(0xFFB91C1C), const Color(0xFF7F1D1D)],
    );
  });

  testWidgets('Tap masing-masing dari 4 tile membuka Bottom Sheet penjelasan yang sesuai',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: StatusTilesGrid(
              tiles: _sampleTiles(),
              tileDetails: _sampleTileDetails(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Recovery time
    await tester.tap(find.text('Recovery time'));
    await tester.pumpAndSettle();
    expect(find.text('Recovery Time'), findsOneWidget);
    expect(find.text('APA MAKSUD METRIK INI?'), findsOneWidget);
    expect(find.text('DATANYA & PERHITUNGANNYA DARI MANA?'), findsOneWidget);
    expect(find.text('INSIGHT & SARAN SAAT INI'), findsOneWidget);
    expect(find.text('Threshold 10.2 km'), findsOneWidget);
    expect(find.text('Load 78'), findsOneWidget);
    expect(find.text('-10%'), findsOneWidget);
    Navigator.of(tester.element(find.text('Recovery Time'))).pop();
    await tester.pumpAndSettle();

    // 2. Readiness
    await tester.tap(find.text('Readiness'));
    await tester.pumpAndSettle();
    expect(find.text('Cukup · 72/100'), findsOneWidget);
    expect(find.text('Form / TSB (40%)'), findsOneWidget);
    expect(find.textContaining('Bobot komponen diredistribusi otomatis'), findsOneWidget);
    Navigator.of(tester.element(find.text('Cukup · 72/100'))).pop();
    await tester.pumpAndSettle();

    // 3. Training load
    await tester.tap(find.text('Training load'));
    await tester.pumpAndSettle();
    expect(find.text('Training Load'), findsOneWidget);
    expect(find.text('Fatigue · ATL (7 hari)'), findsOneWidget);
    expect(find.text('0.92×'), findsOneWidget);
    Navigator.of(tester.element(find.text('Training Load'))).pop();
    await tester.pumpAndSettle();

    // 4. Sleep score
    await tester.tap(find.text('Sleep score'));
    await tester.pumpAndSettle();
    expect(find.text('Sleep Score'), findsOneWidget);
    expect(find.text('7 jam 25 mnt'), findsOneWidget);
    expect(find.text('Mempercepat pulih (-10%)'), findsOneWidget);
  });

  testWidgets('StatusTilesGrid aman saat tiles null dan tileDetails null (fallback — & offline)',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: StatusTilesGrid(
              tiles: null,
              tileDetails: null,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('—'), findsNWidgets(3));
    expect(find.text('— / —'), findsOneWidget);

    final t = AppTheme.dark().extension<AppColorTokens>()!;
    final inkWidgets = tester.widgetList<Ink>(find.byType(Ink)).toList();
    expect(inkWidgets.length, 4);
    for (final ink in inkWidgets) {
      final dec = ink.decoration as BoxDecoration;
      expect(dec.gradient, isNull);
      expect(dec.color, t.surface2);
      final border = dec.border as Border;
      expect(border.top.color, t.line);
    }

    for (final labelText in [
      'Recovery time',
      'Readiness',
      'Training load',
      'Sleep score',
    ]) {
      final text = tester.widget<Text>(find.text(labelText));
      expect(text.style?.color, t.muted);
    }
    expect(tester.widget<Text>(find.text('— / —')).style?.color, t.muted);

    await tester.tap(find.text('Sleep score'));
    await tester.pumpAndSettle();
    expect(find.text('Sleep Score'), findsOneWidget);
    expect(
      find.textContaining('Data tidur terbaru belum tersedia (—)'),
      findsOneWidget,
    );
  });
}

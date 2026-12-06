import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:running_track/core/theme/app_theme.dart';
import 'package:running_track/features/home/domain/home_models.dart';
import 'package:running_track/features/home/presentation/widgets/latest_activity_card.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
    'LatestActivityCard menampilkan Jarak -> Pace -> Dampak, badge Perkiraan & PB, tanpa paragraf narasi panjang',
    (WidgetTester tester) async {
      const longSummary =
          'Narasi panjang ini hanya boleh muncul di Detail Activity dan tidak boleh tampil di kartu Beranda.';

      final activity = ActivitySummaryItem(
        id: 'act-1',
        startedAt: DateTime(2026, 12, 3, 6, 15),
        distanceM: 10000,
        elapsedSec: 3000,
        movingSec: 2980,
        avgPaceSec: 298,
        avgHr: null,
        rtss: 68,
        isEstimated: true,
        matchStatus: 'linked',
        pbBadges: const ['10k'],
        impactAnalysis: const ImpactAnalysis(
          level: 'berat',
          levelLabel: 'Berat',
          verdict: 'on_plan',
          verdictLabel: 'Sesuai rencana',
          headline: 'Stimulus ambang terkendali',
          summary: longSummary,
          recoveryHours: 28,
          isEstimated: true,
          factors: [],
        ),
      );

      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: LatestActivityCard(
              activity: activity,
              onTap: () => tapped = true,
            ),
          ),
        ),
      );

      expect(find.text('10,00 km'), findsOneWidget);
      expect(find.text('4:58 /km'), findsOneWidget);
      expect(find.text('49m 40d'), findsOneWidget);
      expect(find.text('Berat'), findsOneWidget);
      expect(find.text('Pulih ±28 jam'), findsOneWidget);
      expect(find.text('Sesuai rencana'), findsOneWidget);
      expect(find.text('Perkiraan'), findsOneWidget);
      expect(find.text('PB 10K'), findsOneWidget);

      // Paragraf panjang tidak boleh muncul di kartu Beranda (FR-02 AC).
      expect(find.text(longSummary), findsNothing);

      // Verifikasi urutan vertikal: Jarak/Pace -> Blok Dampak.
      final distanceTop = tester.getTopLeft(find.text('10,00 km')).dy;
      final impactTop = tester.getTopLeft(find.text('Berat')).dy;
      expect(distanceTop, lessThan(impactTop));

      await tester.tap(find.byType(LatestActivityCard));
      expect(tapped, isTrue);
    },
  );
}

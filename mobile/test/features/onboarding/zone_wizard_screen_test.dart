import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:running_track/core/theme/app_theme.dart';
import 'package:running_track/features/onboarding/data/onboarding_repository.dart';
import 'package:running_track/features/onboarding/presentation/zone_wizard_screen.dart';

class _SpyOnboardingRepository extends OnboardingRepository {
  _SpyOnboardingRepository() : super(Dio());

  Map<String, dynamic>? lastSavedBody;

  @override
  Future<void> saveZoneSettings(Map<String, dynamic> body) async {
    lastSavedBody = body;
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
    'ZoneWizardScreen memilih HR Zones (% LTHR) sebagai default dan selalu menampilkan Threshold Pace di Ambang Dasar Pelari',
    (WidgetTester tester) async {
      final repo = _SpyOnboardingRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            onboardingRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const ZoneWizardScreen(),
          ),
        ),
      );

      expect(find.text('HR Zones (% LTHR)'), findsOneWidget);
      expect(
        find.text('Disarankan · Berbasis detak jantung ambang (Friel)'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Ambang Dasar Pelari'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Ambang Dasar Pelari'), findsOneWidget);
      expect(find.text('LTHR (bpm) *'), findsOneWidget);
      expect(find.text('HR Max (bpm)'), findsOneWidget);
      expect(find.text('Threshold Pace (mm:ss /km)'), findsOneWidget);
      expect(find.text('Parameter Tambahan Model'), findsNothing);

      // Validasi format salah pada Threshold Pace saat hr_zones aktif tidak boleh diabaikan.
      await tester.enterText(
        find.widgetWithText(TextField, 'Threshold Pace (mm:ss /km)'),
        'abc',
      );
      final saveBtn = find.text('Simpan & Masuk Beranda');
      await tester.scrollUntilVisible(
        saveBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Format Threshold Pace harus mm:ss (contoh 5:00).'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('Format Threshold Pace harus mm:ss (contoh 5:00).'),
        findsOneWidget,
      );
      expect(repo.lastSavedBody, isNull);
    },
  );
}

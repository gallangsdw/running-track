import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:running_track/core/database/app_database.dart';
import 'package:running_track/core/network/dio_client.dart';
import 'package:running_track/core/network/token_storage.dart';
import 'package:running_track/core/theme/app_theme.dart';
import 'package:running_track/features/auth/data/auth_repository.dart';
import 'package:running_track/features/auth/domain/auth_models.dart';
import 'package:running_track/features/auth/presentation/auth_controller.dart';
import 'package:running_track/features/profile/data/profile_repository.dart';
import 'package:running_track/features/profile/domain/profile_models.dart';
import 'package:running_track/features/profile/presentation/profile_controller.dart';
import 'package:running_track/features/profile/presentation/zone_settings_screen.dart';
import 'package:running_track/features/profile/profile_screen.dart';

class _FakeTokenStorage implements TokenStorage {
  @override
  Future<void> clearTokens() async {}
  @override
  Future<String?> readAccessToken() async => 'token';
  @override
  Future<bool> readOnboardingCompleted() async => true;
  @override
  Future<String?> readRefreshToken() async => 'refresh';
  @override
  Future<String?> readUserJson() async => null;
  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {}
  @override
  Future<void> saveUserJson(String json) async {}
  @override
  Future<void> setOnboardingCompleted(bool completed) async {}
}

class _StubAuthController extends AuthController {
  _StubAuthController({
    required super.repository,
    required super.tokenStorage,
    required super.sessionNotifier,
  }) : super(autoInit: false) {
    state = const AuthState(
      status: AuthStatus.authenticated,
      user: AuthUser(id: 'u1', email: 'runner@test.id', name: 'Pelari'),
      needsOnboarding: false,
      intervalsConnected: true,
    );
  }
}

class _StubProfileController extends ProfileController {
  _StubProfileController({required super.repository}) : super(autoLoad: false) {
    state = const ProfileState(
      settings: ProfileSettingsModel(
        userId: 'u1',
        zoneModel: 'hr_zones',
        lthr: 170,
        hrMax: 192,
        thresholdPaceSec: 300,
      ),
      integrationStatus: IntegrationStatusModel(
        connected: true,
        athleteId: 'i123',
      ),
      gears: [
        GearItem(
          id: 'g1',
          type: 'shoe',
          name: 'Novablast 4',
          totalDistanceM: 120000,
          maxDistanceM: 800000,
          isDefault: true,
        ),
      ],
      isInitialLoading: false,
    );
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
      'ZoneSettingsScreen menampilkan 2 blok independen termasuk Threshold Pace saat mode HR Zones aktif',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final dio = Dio();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileControllerProvider.overrideWith(
            (ref) => _StubProfileController(
              repository: ProfileRepository(dio: dio, database: db),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const ZoneSettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('BLOK 1 · AMBANG DASAR PELARI'), findsOneWidget);
    expect(find.text('BLOK 2 · MODEL PENENTU ZONA AKTIF'), findsOneWidget);
    expect(find.text('LTHR (bpm) *'), findsOneWidget);
    expect(find.text('HR Max (bpm)'), findsOneWidget);
    expect(find.text('Threshold Pace (mm:ss /km)'), findsOneWidget);
    expect(find.text('HR Zones (% LTHR)'), findsOneWidget);
  });

  testWidgets(
      'ProfileScreen menampilkan koneksi, zona, gear, ekspor, dan konfirmasi ganda hapus akun',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final dio = Dio();
    final storage = _FakeTokenStorage();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            (ref) => _StubAuthController(
              repository: AuthRepository(
                dio: dio,
                tokenStorage: storage,
                database: db,
              ),
              tokenStorage: storage,
              sessionNotifier: AuthSessionNotifier(),
            ),
          ),
          profileControllerProvider.overrideWith(
            (ref) => _StubProfileController(
              repository: ProfileRepository(dio: dio, database: db),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const ProfileScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Intervals.icu & Impor File'), findsOneWidget);
    expect(find.text('Zona & Ambang Dasar'), findsOneWidget);
    expect(find.text('Gear (Sepatu & Pakaian)'), findsOneWidget);
    expect(find.text('1 sepatu aktif · 0 pakaian aktif'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Hapus Akun Permanen'), 300);
    await tester.ensureVisible(find.text('Hapus Akun Permanen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus Akun Permanen'));
    await tester.pumpAndSettle();

    expect(find.text('Hapus Akun Permanen?'), findsOneWidget);
    await tester.tap(find.text('Lanjutkan'));
    await tester.pumpAndSettle();

    expect(find.text('Konfirmasi Akhir'), findsOneWidget);
  });
}

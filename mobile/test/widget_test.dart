import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:running_track/app.dart';
import 'package:running_track/core/database/app_database.dart';
import 'package:running_track/core/network/dio_client.dart';
import 'package:running_track/core/network/token_storage.dart';
import 'package:running_track/features/auth/data/auth_repository.dart';
import 'package:running_track/features/auth/domain/auth_models.dart';
import 'package:running_track/features/auth/presentation/auth_controller.dart';
import 'package:running_track/features/home/data/home_repository.dart';
import 'package:running_track/features/home/domain/home_models.dart';
import 'package:running_track/features/home/presentation/home_controller.dart';
import 'package:running_track/features/performance/data/performance_repository.dart';
import 'package:running_track/features/performance/domain/performance_models.dart';
import 'package:running_track/features/performance/presentation/performance_controller.dart';
import 'package:running_track/features/plan/data/plan_repository.dart';
import 'package:running_track/features/plan/domain/plan_models.dart';
import 'package:running_track/features/plan/presentation/plan_controller.dart';
import 'package:running_track/features/profile/data/profile_repository.dart';
import 'package:running_track/features/profile/domain/profile_models.dart';
import 'package:running_track/features/profile/presentation/profile_controller.dart';

class _FakeTokenStorage implements TokenStorage {
  @override
  Future<void> clearTokens() async {}

  @override
  Future<String?> readAccessToken() async => 'test-access-token';

  @override
  Future<bool> readOnboardingCompleted() async => true;

  @override
  Future<String?> readRefreshToken() async => 'test-refresh-token';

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

class _TestAuthController extends AuthController {
  _TestAuthController({
    required super.repository,
    required super.tokenStorage,
    required super.sessionNotifier,
  }) : super(autoInit: false) {
    state = const AuthState(
      status: AuthStatus.authenticated,
      user: AuthUser(
        id: 'u1',
        email: 'runner@test.local',
        name: 'Pelari Uji',
      ),
      needsOnboarding: false,
      intervalsConnected: true,
    );
  }
}

class _TestHomeController extends HomeController {
  _TestHomeController({required super.repository}) : super(autoLoad: false) {
    state = const HomeState(
      summary: HomeSummary(
        appMode: 'free',
        tiles: HomeTiles(
          recoveryHours: 12,
          readiness: HomeReadinessTile(
            score: 84,
            status: 'optimal',
            statusLabel: 'Optimal',
          ),
          trainingLoad: HomeTrainingLoadTile(
            todayLoad: 42,
            atl: 50,
            ctl: 48,
            tsb: -2,
          ),
          sleepScore: 81,
        ),
        modeTile: HomeModeTile(
          mode: 'free',
          weeklyDistanceM: 32500,
          weeklyDurationSec: 10800,
          weeklyLoad: 185,
          weeklyRunCount: 4,
        ),
        recentActivities: [],
        syncStatus: HomeSyncStatus(intervalsConnected: true),
      ),
      activities: [],
      totalActivities: 0,
      isInitialLoading: false,
    );
  }
}

class _TestPlanController extends PlanController {
  _TestPlanController({required super.repository}) : super(autoLoad: false) {
    state = const PlanState(
      plan: CurrentPlanData(appMode: 'free'),
      isInitialLoading: false,
    );
  }
}

class _TestPerformanceController extends PerformanceController {
  _TestPerformanceController({required super.repository})
      : super(autoLoad: false) {
    state = const PerformanceState(
      overview: PerformanceOverview(
        range: '3m',
        startDate: '2026-09-01',
        endDate: '2026-12-07',
        current: PmcCurrentSummary(
          ctl: 42.5,
          atl: 44.0,
          tsb: -1.5,
          formStatus: 'optimal',
          formLabel: 'Optimal',
        ),
      ),
      personalBests: [],
      isInitialLoading: false,
    );
  }
}

class _TestProfileController extends ProfileController {
  _TestProfileController({required super.repository}) : super(autoLoad: false) {
    state = const ProfileState(
      settings: ProfileSettingsModel(
        userId: 'u1',
        zoneModel: 'hr_zones',
        lthr: 170,
        thresholdPaceSec: 300,
      ),
      integrationStatus: IntegrationStatusModel(connected: true),
      isInitialLoading: false,
    );
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Menampilkan 4 tab navigasi dan mendukung perpindahan tab', (
    WidgetTester tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final storage = _FakeTokenStorage();
    final dio = Dio();
    final sessionNotifier = AuthSessionNotifier();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          tokenStorageProvider.overrideWithValue(storage),
          dioProvider.overrideWithValue(dio),
          authControllerProvider.overrideWith(
            (ref) => _TestAuthController(
              repository: AuthRepository(
                dio: dio,
                tokenStorage: storage,
                database: db,
              ),
              tokenStorage: storage,
              sessionNotifier: sessionNotifier,
            ),
          ),
          homeControllerProvider.overrideWith(
            (ref) => _TestHomeController(
              repository: HomeRepository(dio: dio, database: db),
            ),
          ),
          planControllerProvider.overrideWith(
            (ref) => _TestPlanController(
              repository: PlanRepository(dio: dio, database: db),
            ),
          ),
          performanceControllerProvider.overrideWith(
            (ref) => _TestPerformanceController(
              repository: PerformanceRepository(dio: dio, database: db),
            ),
          ),
          profileControllerProvider.overrideWith(
            (ref) => _TestProfileController(
              repository: ProfileRepository(dio: dio, database: db),
            ),
          ),
        ],
        child: const RunningTrackApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Beranda'), findsNWidgets(2));
    expect(find.text('Plan'), findsOneWidget);
    expect(find.text('Performa'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);
    expect(find.text('SARAN HARI INI'), findsOneWidget);

    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();
    expect(find.text('TARGET MINGGUAN · MODE FREE'), findsOneWidget);
    expect(find.text('Tambah event'), findsOneWidget);

    await tester.tap(find.text('Performa'));
    await tester.pumpAndSettle();
    expect(find.text('KURVA KEBUGARAN (CTL / ATL / TSB)'), findsOneWidget);

    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('KONEKSI & SINKRONISASI'), findsOneWidget);
    expect(find.text('Zona & Ambang Dasar'), findsOneWidget);
  });
}

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:running_track/core/database/app_database.dart';
import 'package:running_track/core/theme/app_theme.dart';
import 'package:running_track/core/utils/formatters.dart';
import 'package:running_track/features/home/data/home_repository.dart';
import 'package:running_track/features/home/domain/home_models.dart';
import 'package:running_track/features/home/presentation/home_controller.dart';
import 'package:running_track/features/plan/data/plan_repository.dart';
import 'package:running_track/features/plan/domain/plan_models.dart';
import 'package:running_track/features/plan/plan_screen.dart';
import 'package:running_track/features/plan/presentation/block_wizard_screen.dart';
import 'package:running_track/features/plan/presentation/plan_controller.dart';

class _StubHomeController extends HomeController {
  _StubHomeController({
    required super.repository,
    required HomeSummary summary,
  }) : super(autoLoad: false) {
    state = HomeState(summary: summary, isInitialLoading: false);
  }
}

class _StubPlanController extends PlanController {
  _StubPlanController({
    required super.repository,
    required CurrentPlanData plan,
  }) : super(autoLoad: false) {
    state = PlanState(plan: plan, isInitialLoading: false);
  }

  String? lastResolvedAction;
  bool undoCalled = false;
  bool cancelCalled = false;

  @override
  Future<bool> resolveMissedSession(String sessionId, String action) async {
    lastResolvedAction = action;
    return true;
  }

  @override
  Future<bool> undoLatestRevision() async {
    undoCalled = true;
    return true;
  }

  @override
  Future<bool> cancelCurrentPlan() async {
    cancelCalled = true;
    state = state.copyWith(
      plan: const CurrentPlanData(appMode: 'free'),
      isMutating: false,
    );
    await onMutated?.call();
    return true;
  }
}

class _CancelFlowPlanRepository extends PlanRepository {
  _CancelFlowPlanRepository({required super.dio, required super.database});

  bool deleteCalled = false;

  @override
  Future<void> cancelCurrentPlan() async {
    deleteCalled = true;
  }

  @override
  Future<CurrentPlanData> fetchCurrentPlan({String? from, String? to}) async {
    const freeData = CurrentPlanData(appMode: 'free');
    await database.savePayloadJson('plan_current', '{"appMode":"free"}');
    return freeData;
  }
}

class _FakePlanRepository extends PlanRepository {
  _FakePlanRepository({required super.dio, required super.database});

  @override
  Future<BlockPreviewData> previewBlock(Map<String, dynamic> payload) async {
    final isNorwegian = payload['methodology'] == 'norwegian';
    return BlockPreviewData(
      methodology: payload['methodology'] as String,
      requiresRiskConfirmation: isNorwegian,
      riskWarnings: isNorwegian
          ? ['Volume mingguan saat ini < 50 km/minggu untuk blok Norwegian.']
          : const [],
      vdotUsed: 46,
      phases: const [
        BlockPhaseSummary(phase: 'base', weeks: 4),
        BlockPhaseSummary(phase: 'build', weeks: 4),
      ],
      firstWeekPreview: const [
        PlannedSessionModel(
          scheduledDate: '2026-12-08',
          phase: 'base',
          sessionType: 'easy',
          title: 'Easy Aerobik',
          targetDistanceM: 8000,
        ),
      ],
      recoveryEndDate: '2027-03-07',
    );
  }
}

String _ymd(DateTime dt) {
  final mm = dt.month.toString().padLeft(2, '0');
  final dd = dt.day.toString().padLeft(2, '0');
  return '${dt.year}-$mm-$dd';
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('PlanScreen Mode Free menampilkan target mingguan, Tambah event, dan Riwayat race',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final dio = Dio();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeControllerProvider.overrideWith(
            (ref) => _StubHomeController(
              repository: HomeRepository(dio: dio, database: db),
              summary: const HomeSummary(
                appMode: 'free',
                tiles: HomeTiles(
                  recoveryHours: 8,
                  readiness: HomeReadinessTile(statusLabel: 'Optimal'),
                  trainingLoad: HomeTrainingLoadTile(
                    todayLoad: 25,
                    atl: 35,
                    ctl: 40,
                    tsb: 5,
                  ),
                ),
                modeTile: HomeModeTile(
                  mode: 'free',
                  weeklyDistanceM: 12000,
                  weeklyTargetDistanceM: 25000,
                  weeklyTargetSource: 'user',
                ),
                recentActivities: [],
                syncStatus: HomeSyncStatus(intervalsConnected: true),
              ),
            ),
          ),
          planControllerProvider.overrideWith(
            (ref) => _StubPlanController(
              repository: PlanRepository(dio: dio, database: db),
              plan: const CurrentPlanData(appMode: 'free'),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const PlanScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('TARGET MINGGUAN · MODE FREE'), findsOneWidget);
    expect(find.text('12,0 km / 25 km'), findsOneWidget);
    expect(find.text('Ubah target'), findsOneWidget);
    expect(find.text('Tambah event'), findsOneWidget);
    expect(find.text('Riwayat race'), findsOneWidget);
    expect(find.byType(PopupMenuButton<String>), findsNothing);
  });

  testWidgets(
      'PlanScreen Mode Training menampilkan kartu event, strip fase, banner Batalkan, dan prompt hari kosong',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final dio = Dio();
    final weekStart = isoWeekStartLocal(DateTime.now());
    final sessionYmd = _ymd(weekStart.add(const Duration(days: 1)));

    late _StubPlanController controller;
    controller = _StubPlanController(
      repository: PlanRepository(dio: dio, database: db),
      plan: CurrentPlanData(
        appMode: 'training',
        activeBlock: const TrainingBlockModel(
          id: 'b1',
          eventName: 'Jakarta Half Marathon',
          eventDistanceM: 21097,
          eventDate: '2027-03-01',
          methodology: 'threshold',
          status: 'active',
        ),
        sessions: [
          PlannedSessionModel(
            id: 's1',
            blockId: 'b1',
            scheduledDate: sessionYmd,
            phase: 'build',
            sessionType: 'threshold',
            title: 'Cruise Intervals 3x10m',
            targetDistanceM: 11000,
            targetPaceMinSec: 290,
            status: 'scheduled',
          ),
        ],
        needsConfirmationSessions: const [
          PlannedSessionModel(
            id: 's0',
            blockId: 'b1',
            scheduledDate: '2026-12-06',
            phase: 'build',
            sessionType: 'easy',
            title: 'Easy Recovery',
            status: 'needs_confirmation',
          ),
        ],
        latestUndoableRevisionId: 'rev-1',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeControllerProvider.overrideWith(
            (ref) => _StubHomeController(
              repository: HomeRepository(dio: dio, database: db),
              summary: const HomeSummary(
                appMode: 'training',
                tiles: HomeTiles(
                  recoveryHours: 8,
                  readiness: HomeReadinessTile(statusLabel: 'Optimal'),
                  trainingLoad: HomeTrainingLoadTile(
                    todayLoad: 40,
                    atl: 48,
                    ctl: 45,
                    tsb: -3,
                  ),
                ),
                modeTile: HomeModeTile(
                  mode: 'training',
                  block: HomeModeBlockInfo(
                    id: 'b1',
                    eventName: 'Jakarta Half Marathon',
                    eventDistanceM: 21097,
                    eventDate: '2027-03-01',
                    methodology: 'threshold',
                    status: 'active',
                    progressPct: 35,
                    estimatedFinishSec: 6900,
                    daysUntilEvent: 42,
                  ),
                ),
                recentActivities: [],
                syncStatus: HomeSyncStatus(intervalsConnected: true),
              ),
            ),
          ),
          planControllerProvider.overrideWith((ref) => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const PlanScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Jakarta Half Marathon'), findsOneWidget);
    expect(find.text('Progres 35% · Estimasi finish 1:55 · Minggu ini 11,0 km'), findsOneWidget);
    expect(find.text('Base'), findsOneWidget);
    expect(find.text('Build'), findsOneWidget);
    expect(find.text('Peak'), findsOneWidget);
    expect(find.text('Taper'), findsOneWidget);
    expect(find.text('PERUBAHAN RENCANA TERBARU'), findsOneWidget);
    expect(find.text('Batalkan'), findsOneWidget);
    expect(find.text('SKIP ATAU BELUM TERCATAT?'), findsOneWidget);
    expect(find.text('Cruise Intervals 3x10m'), findsOneWidget);

    await tester.tap(find.text('Batalkan'));
    await tester.pump();
    expect(controller.undoCalled, isTrue);

    await tester.tap(find.text('Geser jadwal'));
    await tester.pump();
    expect(controller.lastResolvedAction, 'shift');
  });

  testWidgets(
      'BlockWizardScreen menampilkan dialog peringatan wajib untuk metodologi Norwegian',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final dio = Dio();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          planRepositoryProvider.overrideWithValue(
            _FakePlanRepository(dio: dio, database: db),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const BlockWizardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Step 1
    await tester.enterText(find.byType(TextField).first, 'Jakarta HM');
    await tester.ensureVisible(find.text('Lanjut: Ketersediaan'));
    await tester.tap(find.text('Lanjut: Ketersediaan'));
    await tester.pumpAndSettle();

    // Step 2
    await tester.ensureVisible(find.text('Lanjut: Metodologi'));
    await tester.tap(find.text('Lanjut: Metodologi'));
    await tester.pumpAndSettle();

    // Step 3: pilih Norwegian & Preview
    await tester.ensureVisible(find.text('Norwegian'));
    await tester.tap(find.text('Norwegian'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Lihat Preview'));
    await tester.tap(find.text('Lihat Preview'));
    await tester.pumpAndSettle();

    expect(find.text('Peringatan Risiko Norwegian'), findsOneWidget);
    expect(find.text('Saya paham risikonya, lanjutkan'), findsOneWidget);

    await tester.tap(find.text('Saya paham risikonya, lanjutkan'));
    await tester.pumpAndSettle();

    expect(find.text('KALENDER KANBAN PROGRAM'), findsOneWidget);
    expect(find.text('Minggu 1'), findsOneWidget);
    expect(find.text('Easy Aerobik'), findsOneWidget);
    expect(find.text('8,0 km'), findsOneWidget);
    expect(find.text('Simpan & Aktifkan Program'), findsOneWidget);
  });

  test('PlanController.cancelCurrentPlan memanggil DELETE /plan/current, memperbarui cache, dan memicu refresh Beranda',
      () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _CancelFlowPlanRepository(dio: Dio(), database: db);
    var homeRefreshed = false;

    final controller = PlanController(
      repository: repo,
      autoLoad: false,
      onMutated: () async {
        homeRefreshed = true;
      },
    );

    final ok = await controller.cancelCurrentPlan();
    expect(ok, isTrue);
    expect(repo.deleteCalled, isTrue);
    expect(homeRefreshed, isTrue);
    expect(controller.state.plan?.appMode, 'free');
    expect(await db.getPayloadJson('plan_current'), '{"appMode":"free"}');
  });

  testWidgets(
      'Menu overflow Batalkan / Hapus Plan menampilkan dialog konfirmasi dan bertransisi ke Mode Free',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final dio = Dio();

    final homeController = _StubHomeController(
      repository: HomeRepository(dio: dio, database: db),
      summary: const HomeSummary(
        appMode: 'training',
        tiles: HomeTiles(
          recoveryHours: 8,
          readiness: HomeReadinessTile(statusLabel: 'Optimal'),
          trainingLoad: HomeTrainingLoadTile(
            todayLoad: 40,
            atl: 48,
            ctl: 45,
            tsb: -3,
          ),
        ),
        modeTile: HomeModeTile(
          mode: 'training',
          block: HomeModeBlockInfo(
            id: 'b1',
            eventName: 'Jakarta Half Marathon',
            eventDistanceM: 21097,
            eventDate: '2027-03-01',
            methodology: 'threshold',
            status: 'active',
          ),
          pendingMissedSession: PendingMissedSession(
            id: 's0',
            scheduledDate: '2026-12-06',
            title: 'Easy Run',
            sessionType: 'easy',
          ),
        ),
        recentActivities: [],
        syncStatus: HomeSyncStatus(intervalsConnected: true),
      ),
    );

    final cancelAwarePlanController = _CancelAwarePlanController(
      repository: PlanRepository(dio: dio, database: db),
      onMutated: () async {
        homeController.state = const HomeState(
          summary: HomeSummary(
            appMode: 'free',
            tiles: HomeTiles(
              recoveryHours: 8,
              readiness: HomeReadinessTile(statusLabel: 'Optimal'),
              trainingLoad: HomeTrainingLoadTile(
                todayLoad: 40,
                atl: 48,
                ctl: 45,
                tsb: -3,
              ),
            ),
            modeTile: HomeModeTile(
              mode: 'free',
              weeklyDistanceM: 10000,
              weeklyTargetDistanceM: 20000,
              weeklyTargetSource: 'auto',
            ),
            recentActivities: [],
            syncStatus: HomeSyncStatus(intervalsConnected: true),
          ),
          isInitialLoading: false,
        );
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeControllerProvider.overrideWith((ref) => homeController),
          planControllerProvider.overrideWith((ref) => cancelAwarePlanController),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const PlanScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PopupMenuButton<String>), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();

    expect(find.text('Batalkan / Hapus Plan'), findsOneWidget);
    await tester.tap(find.text('Batalkan / Hapus Plan'));
    await tester.pumpAndSettle();

    expect(find.text('Hapus rencana latihan?'), findsOneWidget);
    expect(
      find.textContaining('Riwayat aktivitas lari yang sudah tercatat tidak akan dihapus'),
      findsOneWidget,
    );
    expect(find.text('Batal'), findsOneWidget);
    expect(find.text('Hapus Plan'), findsOneWidget);

    // Tekan Batal tidak memanggil cancel
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(cancelAwarePlanController.cancelCalled, isFalse);
    expect(find.text('Jakarta Half Marathon'), findsOneWidget);

    // Buka ulang dan konfirmasi Hapus Plan
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batalkan / Hapus Plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus Plan'));
    await tester.pumpAndSettle();

    expect(cancelAwarePlanController.cancelCalled, isTrue);
    expect(find.text('TARGET MINGGUAN · MODE FREE'), findsOneWidget);
    expect(find.text('Tambah event'), findsOneWidget);
    expect(find.byType(PopupMenuButton<String>), findsNothing);
    expect(homeController.state.summary?.appMode, 'free');
    expect(homeController.state.summary?.modeTile.pendingMissedSession, isNull);
  });
}

class _CancelAwarePlanController extends PlanController {
  _CancelAwarePlanController({
    required super.repository,
    super.onMutated,
  }) : super(autoLoad: false) {
    state = const PlanState(
      plan: CurrentPlanData(
        appMode: 'training',
        activeBlock: TrainingBlockModel(
          id: 'b1',
          eventName: 'Jakarta Half Marathon',
          eventDistanceM: 21097,
          eventDate: '2027-03-01',
          methodology: 'threshold',
          status: 'active',
        ),
      ),
      isInitialLoading: false,
    );
  }

  bool cancelCalled = false;

  @override
  Future<bool> cancelCurrentPlan() async {
    cancelCalled = true;
    state = state.copyWith(
      plan: const CurrentPlanData(appMode: 'free'),
      isMutating: false,
    );
    await onMutated?.call();
    return true;
  }
}

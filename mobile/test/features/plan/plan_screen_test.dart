import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:running_track/core/database/app_database.dart';
import 'package:running_track/core/theme/app_theme.dart';
import 'package:running_track/core/theme/app_tokens.dart';
import 'package:running_track/core/utils/formatters.dart';
import 'package:running_track/features/home/data/home_repository.dart';
import 'package:running_track/features/home/domain/home_models.dart';
import 'package:running_track/features/home/presentation/home_controller.dart';
import 'package:running_track/features/plan/data/plan_repository.dart';
import 'package:running_track/features/plan/domain/plan_models.dart';
import 'package:running_track/features/plan/plan_screen.dart';
import 'package:running_track/features/plan/presentation/block_wizard_screen.dart';
import 'package:running_track/features/plan/presentation/plan_controller.dart';
import 'package:running_track/features/plan/presentation/session_detail_screen.dart';

class _StubHomeController extends HomeController {
  _StubHomeController({
    required super.repository,
    required HomeSummary summary,
    List<ActivitySummaryItem> activities = const [],
  }) : super(autoLoad: false) {
    state = HomeState(
      summary: summary,
      activities: activities,
      isInitialLoading: false,
    );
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
  _FakePlanRepository({
    required super.dio,
    required super.database,
    this.sessionDetail,
  });

  final SessionDetailData? sessionDetail;
  Map<String, dynamic>? lastPreviewPayload;
  String? lastUpdatedStatus;

  @override
  Future<SessionDetailData> fetchSessionDetail(String sessionId) async {
    if (sessionDetail != null) return sessionDetail!;
    return super.fetchSessionDetail(sessionId);
  }

  @override
  Future<PlannedSessionModel> updateSession(
    String sessionId, {
    String? notes,
    String? status,
  }) async {
    lastUpdatedStatus = status;
    final base = sessionDetail?.session ??
        PlannedSessionModel(
          id: sessionId,
          blockId: 'b1',
          scheduledDate: '2026-12-10',
          phase: 'base',
          sessionType: 'strength',
          title: 'Strength',
        );
    return PlannedSessionModel(
      id: base.id,
      blockId: base.blockId,
      scheduledDate: base.scheduledDate,
      phase: base.phase,
      sessionType: base.sessionType,
      title: base.title,
      targetDistanceM: base.targetDistanceM,
      targetDurationSec: base.targetDurationSec,
      targetPaceMinSec: base.targetPaceMinSec,
      targetPaceMaxSec: base.targetPaceMaxSec,
      targetHrMin: base.targetHrMin,
      targetHrMax: base.targetHrMax,
      targetLoad: base.targetLoad,
      segments: base.segments,
      notes: notes ?? base.notes,
      status: status ?? base.status,
      linkedActivityId: base.linkedActivityId,
    );
  }

  @override
  Future<BlockPreviewData> previewBlock(Map<String, dynamic> payload) async {
    lastPreviewPayload = Map<String, dynamic>.from(payload);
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
    expect(find.text('Progres 35% · Estimasi finish 1:55'), findsOneWidget);
    expect(find.text('RINGKASAN MINGGUAN'), findsOneWidget);
    expect(find.text('0,00 km / 11,0 km'), findsOneWidget);
    expect(find.text('Base'), findsOneWidget);
    expect(find.text('Build'), findsOneWidget);
    expect(find.text('Peak'), findsOneWidget);
    expect(find.text('Taper'), findsOneWidget);
    expect(find.text('PERUBAHAN RENCANA TERBARU'), findsOneWidget);
    expect(find.text('Batalkan'), findsOneWidget);
    expect(find.text('SKIP ATAU BELUM TERCATAT?'), findsOneWidget);
    expect(find.text('Cruise Intervals 3x10m'), findsOneWidget);

    await tester.ensureVisible(find.text('Batalkan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batalkan'));
    await tester.pump();
    expect(controller.undoCalled, isTrue);

    await tester.ensureVisible(find.text('Geser jadwal'));
    await tester.pumpAndSettle();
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

  test('PlanSessionSegment.fromJson mem-parsing segmen lari dan strength secara defensif', () {
    final runningSeg = PlanSessionSegment.fromJson({
      'label': 'Pemanasan',
      'durationSec': 600,
      'distanceM': 1500,
      'targetPaceMinSec': 360,
      'targetPaceMaxSec': 390,
      'zone': 'z1',
    });
    expect(runningSeg.label, 'Pemanasan');
    expect(runningSeg.category, isNull);
    expect(runningSeg.equipment, isNull);
    expect(runningSeg.sets, isNull);
    expect(runningSeg.reps, isNull);
    expect(runningSeg.restSec, isNull);
    expect(runningSeg.description, isNull);

    final strengthSeg = PlanSessionSegment.fromJson({
      'label': 'DB Goblet Squat',
      'category': 'lower',
      'equipment': 'dumbbell',
      'sets': 3,
      'reps': '10',
      'restSec': 60,
      'zone': 'Z2',
      'description': 'Pegang 1 dumbbell di depan dada untuk quadriceps.',
    });
    expect(strengthSeg.label, 'DB Goblet Squat');
    expect(strengthSeg.categoryLabel, 'Lower');
    expect(strengthSeg.equipmentLabel, 'Dumbbell');
    expect(strengthSeg.sets, 3);
    expect(strengthSeg.reps, '10');
    expect(strengthSeg.restSec, 60);
    expect(
      strengthSeg.description,
      'Pegang 1 dumbbell di depan dada untuk quadriceps.',
    );
  });

  testWidgets('SessionDetailScreen merender MENU WORKOUT untuk sesi strength dan STRUKTUR SEGMEN untuk sesi lari',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final dio = Dio();

    final strengthRepo = _FakePlanRepository(
      dio: dio,
      database: db,
      sessionDetail: const SessionDetailData(
        session: PlannedSessionModel(
          id: 's-str',
          blockId: 'b1',
          scheduledDate: '2026-12-10',
          phase: 'base',
          sessionType: 'strength',
          title: 'Strength A — Lower Body & Upper Push',
          targetDurationSec: 2400,
          targetHrMin: 105,
          targetHrMax: 140,
          targetLoad: 0.30,
          notes: 'Sisakan 2-3 repetisi cadangan (RIR 2-3).',
          segments: [
            PlanSessionSegment(
              label: "Pemanasan Mobilitas 5'",
              category: 'warmup',
              equipment: 'bodyweight',
              durationSec: 300,
              zone: 'Z1',
              description: 'Leg swing dan ankle mobility.',
            ),
            PlanSessionSegment(
              label: 'DB Goblet Squat',
              category: 'lower',
              equipment: 'dumbbell',
              sets: 3,
              reps: '10',
              restSec: 60,
              zone: 'Z2',
              description:
                  'Pegang 1 dumbbell di depan dada. Turun perlahan hingga paha sejajar lantai.',
            ),
          ],
        ),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          planRepositoryProvider.overrideWithValue(strengthRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const SessionDetailScreen(
            key: ValueKey('s-str'),
            sessionId: 's-str',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('FOKUS & PANDUAN SESI'), findsOneWidget);
    expect(find.text('ESTIMASI DURASI'), findsOneWidget);
    expect(find.text('TARGET HR'), findsOneWidget);
    expect(find.text('TARGET LOAD'), findsOneWidget);
    expect(find.text('0.30'), findsOneWidget);
    expect(find.text('PERALATAN'), findsOneWidget);
    expect(find.text('TARGET PACE UTAMA'), findsNothing);
    expect(find.text('MENU WORKOUT'), findsOneWidget);
    expect(find.text('0/2 selesai'), findsOneWidget);
    expect(find.text('PEMANASAN'), findsOneWidget);
    expect(find.text('GERAKAN INTI'), findsOneWidget);
    expect(find.text('STRUKTUR SEGMEN'), findsNothing);
    expect(find.text('DB Goblet Squat'), findsOneWidget);
    expect(find.text('Lower'), findsOneWidget);
    expect(find.text('Dumbbell'), findsOneWidget);
    expect(find.text('Z2'), findsOneWidget);
    expect(find.text('3×10'), findsOneWidget);
    expect(find.text('Istirahat 60 dtk'), findsOneWidget);
    expect(
      find.text(
        'Pegang 1 dumbbell di depan dada. Turun perlahan hingga paha sejajar lantai.',
      ),
      findsOneWidget,
    );

    // Tap workout item to toggle checklist progress
    await tester.ensureVisible(find.text('DB Goblet Squat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DB Goblet Squat'));
    await tester.pumpAndSettle();
    expect(find.text('1/2 selesai'), findsOneWidget);

    // Tap Tandai Selesai to update status
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Tandai Selesai'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tandai Selesai'));
    await tester.pumpAndSettle();
    expect(strengthRepo.lastUpdatedStatus, 'completed');

    final runRepo = _FakePlanRepository(
      dio: dio,
      database: db,
      sessionDetail: const SessionDetailData(
        session: PlannedSessionModel(
          id: 's-run',
          blockId: 'b1',
          scheduledDate: '2026-12-11',
          phase: 'base',
          sessionType: 'easy',
          title: 'Easy Aerobik',
          targetDistanceM: 8000,
          targetDurationSec: 2700,
          targetPaceMinSec: 330,
          targetPaceMaxSec: 360,
          segments: [
            PlanSessionSegment(
              label: 'Easy Run',
              distanceM: 8000,
              durationSec: 2700,
              targetPaceMinSec: 330,
              targetPaceMaxSec: 360,
              zone: 'z2',
            ),
          ],
        ),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          planRepositoryProvider.overrideWithValue(runRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const SessionDetailScreen(
            key: ValueKey('s-run'),
            sessionId: 's-run',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('TARGET JARAK'), findsOneWidget);
    expect(find.text('TARGET PACE UTAMA'), findsOneWidget);
    expect(find.text('STRUKTUR SEGMEN'), findsOneWidget);
    expect(find.text('MENU WORKOUT'), findsNothing);
    expect(find.text('Easy Run'), findsNWidgets(2));
    expect(find.textContaining('8,0 km'), findsWidgets);

    final restRepo = _FakePlanRepository(
      dio: dio,
      database: db,
      sessionDetail: const SessionDetailData(
        session: PlannedSessionModel(
          id: 's-rest',
          blockId: 'b1',
          scheduledDate: '2026-12-12',
          phase: 'base',
          sessionType: 'rest',
          title: 'Istirahat / Pemulihan',
        ),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          planRepositoryProvider.overrideWithValue(restRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const SessionDetailScreen(
            key: ValueKey('s-rest'),
            sessionId: 's-rest',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PEMULIHAN & ISTIRAHAT'), findsOneWidget);
    expect(find.text('TARGET PACE UTAMA'), findsNothing);
  });

  testWidgets('BlockWizardScreen mengirim includeStrength sesuai toggle di Langkah 2',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = _FakePlanRepository(dio: Dio(), database: db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          planRepositoryProvider.overrideWithValue(repo),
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

    // Step 2: verifikasi toggle strength default aktif lalu matikan
    expect(find.text('Sertakan Strength Training (Dumbbell)'), findsOneWidget);
    final switchWidget = tester.widget<SwitchListTile>(
      find.byType(SwitchListTile),
    );
    expect(switchWidget.value, isTrue);

    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Lanjut: Metodologi'));
    await tester.tap(find.text('Lanjut: Metodologi'));
    await tester.pumpAndSettle();

    // Step 3: Lihat Preview
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lihat Preview'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lihat Preview'));
    await tester.pumpAndSettle();

    expect(repo.lastPreviewPayload?['includeStrength'], isFalse);
  });

  testWidgets(
      'PlanScreen Mode Training merender hierarki Hero colorful -> Ringkasan Mingguan -> Strip Fase dan membedakan sesi Lari vs Strength',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final dio = Dio();
    final weekStart = isoWeekStartLocal(DateTime.now());
    final monYmd = _ymd(weekStart);
    final tueYmd = _ymd(weekStart.add(const Duration(days: 1)));
    final wedYmd = _ymd(weekStart.add(const Duration(days: 2)));
    final thuYmd = _ymd(weekStart.add(const Duration(days: 3)));
    final nextWeekYmd = _ymd(weekStart.add(const Duration(days: 7)));

    final controller = _StubPlanController(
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
            scheduledDate: monYmd,
            phase: 'base',
            sessionType: 'easy',
            title: 'Easy Aerobik',
            targetDistanceM: 8000,
            targetPaceMinSec: 340,
            status: 'completed',
          ),
          PlannedSessionModel(
            id: 's2',
            blockId: 'b1',
            scheduledDate: tueYmd,
            phase: 'base',
            sessionType: 'threshold',
            title: 'Cruise Intervals 3x10m',
            targetDistanceM: 11000,
            targetPaceMinSec: 290,
            status: 'scheduled',
          ),
          PlannedSessionModel(
            id: 's3',
            blockId: 'b1',
            scheduledDate: wedYmd,
            phase: 'base',
            sessionType: 'strength',
            title: 'Strength A — Lower Body & Upper Push',
            targetDurationSec: 2400,
            status: 'scheduled',
          ),
          PlannedSessionModel(
            id: 's4',
            blockId: 'b1',
            scheduledDate: thuYmd,
            phase: 'base',
            sessionType: 'rest',
            title: 'Istirahat / Pemulihan',
            status: 'scheduled',
          ),
          PlannedSessionModel(
            id: 's5',
            blockId: 'b1',
            scheduledDate: nextWeekYmd,
            phase: 'build',
            sessionType: 'easy',
            title: 'Easy Minggu 2',
            targetDistanceM: 7000,
            status: 'scheduled',
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeControllerProvider.overrideWith(
            (ref) => _StubHomeController(
              repository: HomeRepository(dio: dio, database: db),
              activities: [
                ActivitySummaryItem(
                  id: 'a-run-linked',
                  sportType: 'Run',
                  startedAt: weekStart.add(const Duration(hours: 6)),
                  distanceM: 8000,
                  elapsedSec: 2700,
                  movingSec: 2700,
                  isEstimated: false,
                  matchStatus: 'linked',
                  pbBadges: const [],
                ),
                ActivitySummaryItem(
                  id: 'a-run-extra',
                  sportType: 'Run',
                  startedAt: weekStart.add(const Duration(days: 1, hours: 7)),
                  distanceM: 4000,
                  elapsedSec: 1400,
                  movingSec: 1400,
                  isEstimated: false,
                  matchStatus: 'extra',
                  pbBadges: const [],
                ),
                ActivitySummaryItem(
                  id: 'a-strength',
                  sportType: 'Strength',
                  startedAt: weekStart.add(const Duration(days: 2, hours: 7)),
                  distanceM: 0,
                  elapsedSec: 2400,
                  movingSec: 2400,
                  isEstimated: false,
                  matchStatus: 'linked',
                  pbBadges: const [],
                ),
              ],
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

    // Verifikasi urutan vertikal: Hero -> Ringkasan Mingguan -> Strip Fase -> Daftar Sesi
    final heroY = tester.getTopLeft(find.text('Jakarta Half Marathon')).dy;
    final weeklyY = tester.getTopLeft(find.text('RINGKASAN MINGGUAN')).dy;
    final phaseY = tester.getTopLeft(find.text('Base')).dy;
    final sessionY = tester.getTopLeft(find.text('Cruise Intervals 3x10m')).dy;
    expect(heroY, lessThan(weeklyY));
    expect(weeklyY, lessThan(phaseY));
    expect(phaseY, lessThan(sessionY));

    // Verifikasi Hero Card colorful (LinearGradient + teks putih kontras)
    final heroTitle = tester.widget<Text>(find.text('Jakarta Half Marathon'));
    expect(heroTitle.style?.color, Colors.white);
    final heroContainer = tester.widget<Container>(
      find.ancestor(
        of: find.text('Jakarta Half Marathon'),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).gradient is LinearGradient,
        ),
      ).first,
    );
    expect((heroContainer.decoration as BoxDecoration).gradient, isA<LinearGradient>());

    // Verifikasi Card Ringkasan Mingguan
    expect(find.text('Minggu 1/2'), findsOneWidget);
    expect(find.text('Weekly Mileage'), findsOneWidget);
    expect(find.text('12,0 km / 19,0 km'), findsOneWidget);
    expect(find.text('1/3 sesi selesai'), findsOneWidget);
    expect(find.text('Lari: 2'), findsOneWidget);
    expect(find.text('Strength: 1'), findsOneWidget);

    // Verifikasi pembeda visual sesi Lari vs Strength
    // (1 ikon directions_run ada di chip Ringkasan Mingguan + 2 pada 2 sesi Lari)
    expect(find.byIcon(Icons.directions_run_rounded), findsNWidgets(3));
    // (1 ikon fitness_center ada di chip Ringkasan Mingguan + 1 pada sesi Strength)
    expect(find.byIcon(Icons.fitness_center_rounded), findsNWidgets(2));
    expect(find.text('STRENGTH'), findsOneWidget);

    final strengthContainer = tester.widget<Container>(
      find.ancestor(
        of: find.text('STRENGTH'),
        matching: find.byWidgetPredicate((w) {
          if (w is! Container || w.decoration is! BoxDecoration) return false;
          final border = (w.decoration as BoxDecoration).border;
          if (border is! Border) return false;
          return border.top.color ==
              AppColorTokens.dark.fatigue.withValues(alpha: 0.35);
        }),
      ).first,
    );
    expect(strengthContainer, isNotNull);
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

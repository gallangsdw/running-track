import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/formatters.dart';
import '../home/domain/home_models.dart';
import '../home/presentation/home_controller.dart';
import 'domain/plan_models.dart';
import 'presentation/plan_controller.dart';
import 'presentation/widgets/pause_mode_sheet.dart';

class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  DateTime _selectedWeekStart = isoWeekStartLocal(DateTime.now());

  void _shiftWeek(int deltaWeeks) {
    setState(() {
      _selectedWeekStart =
          _selectedWeekStart.add(Duration(days: deltaWeeks * 7));
    });
  }

  String _toYmd(DateTime d) {
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }

  Future<void> _openWeeklyTargetEditor(int? currentTargetM) async {
    final t = context.tokens;
    final controller = TextEditingController(
      text: currentTargetM != null
          ? (currentTargetM / 1000).round().toString()
          : '',
    );

    final result = await showModalBottomSheet<int?>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Target Jarak Mingguan (Mode Free)',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'Isi target km per minggu (5–300 km), atau reset agar sistem menghitung otomatis dari rata-rata 4 minggu terakhir.',
                style: TextStyle(color: t.muted, fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Target Mingguan (km)',
                  hintText: '25',
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(-1),
                      child: const Text('Pakai Otomatis'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        final km = int.tryParse(controller.text.trim());
                        if (km == null || km < 5 || km > 300) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content:
                                  Text('Masukkan target antara 5–300 km.'),
                            ),
                          );
                          return;
                        }
                        Navigator.of(ctx).pop(km * 1000);
                      },
                      child: const Text('Simpan Target'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (result == null) return;
    final meters = result == -1 ? null : result;
    final ok = await ref
        .read(planControllerProvider.notifier)
        .updateWeeklyTargetDistanceM(meters);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            meters == null
                ? 'Target mingguan dikembalikan ke mode otomatis.'
                : 'Target mingguan diperbarui ke ${(meters / 1000).round()} km.',
          ),
        ),
      );
    }
  }

  Future<void> _confirmAndCancelPlan() async {
    final t = context.tokens;
    final messenger = ScaffoldMessenger.of(context);
    var deleting = false;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: !deleting,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text(
                'Hapus rencana latihan?',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              content: const Text(
                'Jadwal latihan mendatang pada block ini akan dihentikan (termasuk mengakhiri Mode Jeda bila aktif) dan aplikasi akan kembali ke Mode Free. Riwayat aktivitas lari yang sudah tercatat tidak akan dihapus.',
                style: TextStyle(fontSize: 13.5, height: 1.4),
              ),
              actions: [
                TextButton(
                  onPressed:
                      deleting ? null : () => Navigator.of(ctx).pop(null),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: t.hr,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: deleting
                      ? null
                      : () async {
                          setDialogState(() => deleting = true);
                          final ok = await ref
                              .read(planControllerProvider.notifier)
                              .cancelCurrentPlan();
                          if (!ctx.mounted) return;
                          Navigator.of(ctx).pop(ok);
                        },
                  child: deleting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Hapus Plan'),
                ),
              ],
            );
          },
        );
      },
    );

    if (!mounted || confirmed == null) return;
    if (confirmed) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Rencana latihan dihapus. Kembali ke Mode Free.'),
        ),
      );
    } else {
      final err = ref.read(planControllerProvider).errorMessage;
      messenger.showSnackBar(
        SnackBar(
          content: Text(err ?? 'Gagal menghapus rencana latihan.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final planState = ref.watch(planControllerProvider);
    final homeState = ref.watch(homeControllerProvider);
    final plan = planState.plan;
    final homeSummary = homeState.summary;
    final canCancelPlan = plan != null &&
        (plan.activeBlock != null ||
            plan.appMode == 'training' ||
            plan.appMode == 'recovery' ||
            plan.appMode == 'jeda');

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Plan',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        actions: [
          if (plan?.activeBlock != null)
            IconButton(
              tooltip: 'Mode Jeda',
              onPressed: () => showPauseModeSheet(
                context,
                activePause: plan?.activePause,
                onStartPause: ({required reason, plannedEndDate}) => ref
                    .read(planControllerProvider.notifier)
                    .startPause(
                      reason: reason,
                      plannedEndDate: plannedEndDate,
                    ),
                onEndPause: () =>
                    ref.read(planControllerProvider.notifier).endPause(),
              ),
              icon: const Icon(Icons.pause_circle_outline_rounded),
            ),
          IconButton(
            tooltip: 'Riwayat Race',
            onPressed: () => context.push('/plan/races'),
            icon: const Icon(Icons.emoji_events_outlined),
          ),
          if (canCancelPlan)
            PopupMenuButton<String>(
              tooltip: 'Opsi Plan',
              onSelected: (value) {
                if (value == 'cancel_plan') {
                  _confirmAndCancelPlan();
                }
              },
              itemBuilder: (ctx) => [
                PopupMenuItem<String>(
                  value: 'cancel_plan',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.delete_outline_rounded, color: t.hr, size: 18),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Batalkan / Hapus Plan',
                          style: TextStyle(
                            color: t.hr,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: RefreshIndicator(
        color: t.accent,
        onRefresh: () => ref.read(planControllerProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            if (planState.isOffline) _OfflineBanner(t: t),
            if (planState.errorMessage != null && plan == null) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        planState.errorMessage!,
                        style: TextStyle(color: t.hr, fontSize: 13.5),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () =>
                            ref.read(planControllerProvider.notifier).refresh(),
                        child: const Text('Coba lagi'),
                      ),
                    ],
                  ),
                ),
              ),
            ] else if (planState.isInitialLoading && plan == null) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
            ] else if (plan?.appMode == 'jeda' && plan?.activePause != null) ...[
              _PauseActiveCard(
                pause: plan!.activePause!,
                mutating: planState.isMutating,
                onEndPause: () =>
                    ref.read(planControllerProvider.notifier).endPause(),
              ),
              const SizedBox(height: 12),
              if (plan.activeBlock != null)
                _buildTrainingContent(
                  t: t,
                  plan: plan,
                  planState: planState,
                  homeSummary: homeSummary,
                  activities: homeState.activities,
                ),
            ] else if (plan?.activeBlock == null) ...[
              _buildFreeContent(t: t, homeSummary: homeSummary),
            ] else ...[
              _buildTrainingContent(
                t: t,
                plan: plan!,
                planState: planState,
                homeSummary: homeSummary,
                activities: homeState.activities,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFreeContent({
    required AppColorTokens t,
    required HomeSummary? homeSummary,
  }) {
    final modeTile = homeSummary?.modeTile;
    final weeklyDistM = modeTile?.weeklyDistanceM ?? 0;
    final targetM = modeTile?.weeklyTargetDistanceM ?? 20000;
    final progress = targetM > 0 ? (weeklyDistM / targetM).clamp(0.0, 1.0) : 0.0;
    final isAuto = modeTile?.weeklyTargetSource != 'user';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'TARGET MINGGUAN · MODE FREE',
                      style: TextStyle(
                        color: t.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const Spacer(),
                    if (isAuto)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: t.surface2,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Otomatis',
                          style: TextStyle(
                            color: t.muted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${formatDistanceKm(weeklyDistM, decimals: 1)} / ${(targetM / 1000).round()} km',
                  style: AppTheme.tabularNums(
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    backgroundColor: t.surface2,
                    color: t.accent,
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () =>
                      _openWeeklyTargetEditor(modeTile?.weeklyTargetDistanceM),
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('Ubah target'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LATIHAN TERSTRUKTUR',
                  style: TextStyle(
                    color: t.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Punya Target Race Berikutnya?',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Susun Training Block adaptif (5K, 10K, HM, FM, atau custom) dengan 6 metodologi latihan, auto-shift, dan target pace/HR harian.',
                  style: TextStyle(color: t.muted, fontSize: 13.5, height: 1.4),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () => context.push('/plan/wizard'),
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: const Text('Tambah event'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            onTap: () => context.push('/plan/races'),
            leading: Icon(Icons.emoji_events_outlined, color: t.accent),
            title: const Text(
              'Riwayat race',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              'Lihat catatan race dan training block terdahulu',
              style: TextStyle(color: t.muted, fontSize: 12.5),
            ),
            trailing: Icon(Icons.chevron_right, color: t.muted),
          ),
        ),
      ],
    );
  }

  Widget _buildTrainingContent({
    required AppColorTokens t,
    required CurrentPlanData plan,
    required PlanState planState,
    required HomeSummary? homeSummary,
    required List<ActivitySummaryItem> activities,
  }) {
    final block = plan.activeBlock!;
    final homeBlock = homeSummary?.modeTile.block;
    final nonRest = plan.sessions.where((s) => s.sessionType != 'rest').toList();
    final completedNonRest =
        nonRest.where((s) => s.status == 'completed').length;
    final fallbackPct =
        nonRest.isNotEmpty ? (completedNonRest / nonRest.length * 100).round() : 0;
    final progressPct = (homeBlock?.progressPct ?? fallbackPct).clamp(0, 100);
    final estFinish = homeBlock?.estimatedFinishSec;

    final weekStartStr = _toYmd(_selectedWeekStart);
    final weekEndStr =
        _toYmd(_selectedWeekStart.add(const Duration(days: 6)));

    final weekSessions = plan.sessions
        .where(
          (s) =>
              s.scheduledDate.compareTo(weekStartStr) >= 0 &&
              s.scheduledDate.compareTo(weekEndStr) <= 0,
        )
        .toList();

    final seenActivityIds = <String>{};
    final allActivities = <ActivitySummaryItem>[];
    for (final a in activities) {
      if (seenActivityIds.add(a.id)) allActivities.add(a);
    }
    for (final a in homeSummary?.recentActivities ?? const <ActivitySummaryItem>[]) {
      if (seenActivityIds.add(a.id)) allActivities.add(a);
    }

    final weekTargetDistM = weekSessions
        .where((s) => s.status != 'skipped')
        .fold<int>(0, (sum, s) => sum + (s.targetDistanceM ?? 0));

    final weekActualDistM = allActivities.where((a) {
      if (a.isStrength) return false;
      final d = _toYmd(a.startedAt.toLocal());
      return d.compareTo(weekStartStr) >= 0 && d.compareTo(weekEndStr) <= 0;
    }).fold<int>(0, (sum, a) => sum + a.distanceM);

    final weekNonRest =
        weekSessions.where((s) => s.sessionType != 'rest').toList();
    final weekCompletedCount =
        weekNonRest.where((s) => s.status == 'completed').length;
    final weekRunCount =
        weekNonRest.where((s) => s.sessionType != 'strength').length;
    final weekStrengthCount =
        weekNonRest.where((s) => s.sessionType == 'strength').length;

    DateTime? firstWeek;
    DateTime? lastWeek;
    for (final s in plan.sessions) {
      final parsed = DateTime.tryParse('${s.scheduledDate}T00:00:00');
      if (parsed == null) continue;
      final ws = isoWeekStartLocal(parsed);
      if (firstWeek == null || ws.isBefore(firstWeek)) firstWeek = ws;
      if (lastWeek == null || ws.isAfter(lastWeek)) lastWeek = ws;
    }
    int? totalWeeks;
    int? weekIndex;
    if (firstWeek != null && lastWeek != null) {
      totalWeeks = (lastWeek.difference(firstWeek).inDays ~/ 7) + 1;
      final rawIdx = (_selectedWeekStart.difference(firstWeek).inDays ~/ 7) + 1;
      if (rawIdx >= 1 && rawIdx <= totalWeeks) {
        weekIndex = rawIdx;
      }
    }

    final activePhase = weekSessions.isNotEmpty
        ? weekSessions.first.phase
        : (plan.sessions.isNotEmpty ? plan.sessions.first.phase : 'base');

    final extraRunsInWeek = activities.where((a) {
      if (a.matchStatus != 'extra') return false;
      final d = _toYmd(a.startedAt.toLocal());
      return d.compareTo(weekStartStr) >= 0 && d.compareTo(weekEndStr) <= 0;
    }).toList();

    final daysUntilEvent = homeBlock?.daysUntilEvent ??
        _daysUntil(block.eventDate);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Card Utama (Hero Tujuan Besar — Colorful & Standout)
        _TrainingHeroCard(
          block: block,
          daysUntilEvent: daysUntilEvent,
          progressPct: progressPct.toDouble(),
          estFinishSec: estFinish,
          onOpenPause: () => showPauseModeSheet(
            context,
            activePause: plan.activePause,
            onStartPause: ({required reason, plannedEndDate}) => ref
                .read(planControllerProvider.notifier)
                .startPause(
                  reason: reason,
                  plannedEndDate: plannedEndDate,
                ),
            onEndPause: () =>
                ref.read(planControllerProvider.notifier).endPause(),
          ),
          onOpenRaces: () => context.push('/plan/races'),
        ),
        const SizedBox(height: 12),

        // 2. Card Ringkasan Mingguan
        _WeeklySummaryCard(
          weekIndex: weekIndex,
          totalWeeks: totalWeeks,
          weekRangeLabel: formatWeekRange(_selectedWeekStart),
          actualDistanceM: weekActualDistM,
          targetDistanceM: weekTargetDistM,
          completedSessions: weekCompletedCount,
          totalSessions: weekNonRest.length,
          runSessionCount: weekRunCount,
          strengthSessionCount: weekStrengthCount,
        ),
        const SizedBox(height: 12),

        // 3. Strip Fase Base / Build / Peak / Taper
        _PhaseStrip(activePhase: activePhase),
        const SizedBox(height: 12),

        // 3. Banner Perubahan Rencana Terbaru + Batalkan (Undo)
        if (plan.latestUndoableRevisionId != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: t.pace.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: t.pace.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Icon(Icons.history_rounded, color: t.pace, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PERUBAHAN RENCANA TERBARU',
                        style: TextStyle(
                          color: t.pace,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Rencana digeser otomatis.',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: planState.isMutating
                      ? null
                      : () => ref
                          .read(planControllerProvider.notifier)
                          .undoLatestRevision(),
                  child: Text(
                    'Batalkan',
                    style: TextStyle(
                      color: t.pace,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 4. Prompt Hari Kosong
        if (plan.needsConfirmationSessions.isNotEmpty) ...[
          _MissedSessionPromptCard(
            session: plan.needsConfirmationSessions.first,
            busy: planState.isMutating,
            onResolve: (action) => ref
                .read(planControllerProvider.notifier)
                .resolveMissedSession(
                  plan.needsConfirmationSessions.first.id,
                  action,
                ),
          ),
          const SizedBox(height: 12),
        ],

        // 5. Navigasi Mingguan
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => _shiftWeek(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: Text(
                    formatWeekRange(_selectedWeekStart),
                    textAlign: TextAlign.center,
                    style: AppTheme.tabularNums(
                      const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => _shiftWeek(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // 6. Daftar Sesi Mingguan
        if (weekSessions.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Tidak ada sesi terjadwal di minggu ini.',
                style: TextStyle(color: t.muted, fontSize: 13),
              ),
            ),
          )
        else
          ...weekSessions.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _SessionTileCard(
                session: s,
                onTap: s.id.isNotEmpty
                    ? () => context.push('/plan/sessions/${s.id}')
                    : null,
              ),
            ),
          ),

        // 7. Lari Tambahan di minggu terpilih
        if (extraRunsInWeek.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'LARI TAMBAHAN MINGGU INI',
            style: TextStyle(
              color: t.muted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 8),
          ...extraRunsInWeek.map(
            (a) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  onTap: () => context.push('/activities/${a.id}'),
                  title: Text(
                    a.displayTitle,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${formatDateShort(a.startedAt)} · ${formatDistanceKm(a.distanceM, decimals: 1)} · ${formatPace(a.avgPaceSec)}',
                    style: AppTheme.tabularNums(
                      TextStyle(color: t.muted, fontSize: 12.5),
                    ),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: t.surface2,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Tambahan',
                      style: TextStyle(
                        color: t.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  int? _daysUntil(String ymd) {
    final target = DateTime.tryParse('${ymd}T00:00:00');
    if (target == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = target.difference(today).inDays;
    return diff < 0 ? 0 : diff;
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.t});

  final AppColorTokens t;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: t.surface2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: t.line),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 16, color: t.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Mode offline — menampilkan data cache terakhir.',
              style: TextStyle(color: t.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _PauseActiveCard extends StatelessWidget {
  const _PauseActiveCard({
    required this.pause,
    required this.mutating,
    required this.onEndPause,
  });

  final PausePeriodModel pause;
  final bool mutating;
  final Future<bool> Function() onEndPause;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.pause_circle_filled_rounded, color: t.warning),
                const SizedBox(width: 8),
                Text(
                  'MODE JEDA AKTIF · ${pause.reasonLabel.toUpperCase()}',
                  style: TextStyle(
                    color: t.warning,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Program latihan sedang dijeda sejak ${formatDateShort(pause.startedAt)}.'
              '${pause.plannedEndDate != null ? ' Perkiraan kembali: ${formatShortYmdDate(pause.plannedEndDate!)}.' : ''}',
              style: TextStyle(color: t.muted, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: mutating ? null : onEndPause,
              child: const Text('Akhiri jeda'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrainingHeroCard extends StatelessWidget {
  const _TrainingHeroCard({
    required this.block,
    required this.daysUntilEvent,
    required this.progressPct,
    required this.estFinishSec,
    required this.onOpenPause,
    required this.onOpenRaces,
  });

  final TrainingBlockModel block;
  final int? daysUntilEvent;
  final double progressPct;
  final int? estFinishSec;
  final VoidCallback onOpenPause;
  final VoidCallback onOpenRaces;

  @override
  Widget build(BuildContext context) {
    final subtitleColor = Colors.white.withValues(alpha: 0.88);
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF15803D), Color(0xFF0F5132)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -12,
              top: -10,
              child: IgnorePointer(
                child: Icon(
                  Icons.flag_rounded,
                  size: 96,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${block.methodologyLabel.toUpperCase()} · ${formatDistanceKm(block.eventDistanceM, decimals: 1)}',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: subtitleColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      if (daysUntilEvent != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Text(
                            'H-$daysUntilEvent',
                            style: AppTheme.tabularNums(
                              const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    block.eventName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      'Progres ${progressPct.round()}%',
                      if (estFinishSec != null)
                        'Estimasi finish ${formatEstimatedFinish(estFinishSec)}',
                    ].join(' · '),
                    style: AppTheme.tabularNums(
                      TextStyle(
                        color: subtitleColor,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: (progressPct / 100.0).clamp(0.0, 1.0),
                      minHeight: 7,
                      backgroundColor: Colors.white.withValues(alpha: 0.22),
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: Colors.white.withValues(alpha: 0.12),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                        onPressed: onOpenPause,
                        child: const Text('··· Jeda'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: Colors.white.withValues(alpha: 0.12),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                        onPressed: onOpenRaces,
                        child: const Text('Riwayat race'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeeklySummaryCard extends StatelessWidget {
  const _WeeklySummaryCard({
    required this.weekIndex,
    required this.totalWeeks,
    required this.weekRangeLabel,
    required this.actualDistanceM,
    required this.targetDistanceM,
    required this.completedSessions,
    required this.totalSessions,
    required this.runSessionCount,
    required this.strengthSessionCount,
  });

  final int? weekIndex;
  final int? totalWeeks;
  final String weekRangeLabel;
  final int actualDistanceM;
  final int targetDistanceM;
  final int completedSessions;
  final int totalSessions;
  final int runSessionCount;
  final int strengthSessionCount;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final progress = targetDistanceM > 0
        ? (actualDistanceM / targetDistanceM).clamp(0.0, 1.0)
        : 0.0;
    final pctLabel = targetDistanceM > 0
        ? '${(actualDistanceM / targetDistanceM * 100).round()}%'
        : null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'RINGKASAN MINGGUAN',
                    style: TextStyle(
                      color: t.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                if (weekIndex != null && totalWeeks != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: t.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Minggu $weekIndex/$totalWeeks',
                      style: AppTheme.tabularNums(
                        TextStyle(
                          color: t.accent,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  )
                else
                  Text(
                    weekRangeLabel,
                    style: AppTheme.tabularNums(
                      TextStyle(
                        color: t.muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            if (weekIndex != null && totalWeeks != null) ...[
              const SizedBox(height: 2),
              Text(
                weekRangeLabel,
                style: AppTheme.tabularNums(
                  TextStyle(
                    color: t.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  'Weekly Mileage',
                  style: TextStyle(
                    color: t.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (pctLabel != null)
                  Text(
                    pctLabel,
                    style: AppTheme.tabularNums(
                      TextStyle(
                        color: t.pace,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              targetDistanceM > 0
                  ? '${formatDistanceKm(actualDistanceM, decimals: 1)} / ${formatDistanceKm(targetDistanceM, decimals: 1)}'
                  : formatDistanceKm(actualDistanceM, decimals: 1),
              style: AppTheme.tabularNums(
                const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 7,
                backgroundColor: t.surface2,
                color: t.pace,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _SummaryMetricChip(
                  icon: Icons.check_circle_outline_rounded,
                  label: '$completedSessions/$totalSessions sesi selesai',
                  color: t.accent,
                  backgroundColor: t.accent.withValues(alpha: 0.12),
                ),
                _SummaryMetricChip(
                  icon: Icons.directions_run_rounded,
                  label: 'Lari: $runSessionCount',
                  color: t.pace,
                  backgroundColor: t.pace.withValues(alpha: 0.12),
                ),
                _SummaryMetricChip(
                  icon: Icons.fitness_center_rounded,
                  label: 'Strength: $strengthSessionCount',
                  color: t.fatigue,
                  backgroundColor: t.fatigue.withValues(alpha: 0.12),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryMetricChip extends StatelessWidget {
  const _SummaryMetricChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.backgroundColor,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppTheme.tabularNums(
              TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhaseStrip extends StatelessWidget {
  const _PhaseStrip({required this.activePhase});

  final String activePhase;

  static const _phases = [
    ('base', 'Base'),
    ('build', 'Build'),
    ('peak', 'Peak'),
    ('taper', 'Taper'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: [
        for (var i = 0; i < _phases.length; i++) ...[
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: activePhase == _phases[i].$1
                    ? t.accent.withValues(alpha: 0.16)
                    : t.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: activePhase == _phases[i].$1 ? t.accent : t.line,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                _phases[i].$2,
                style: TextStyle(
                  color: activePhase == _phases[i].$1 ? t.accent : t.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          if (i < _phases.length - 1) const SizedBox(width: 6),
        ],
      ],
    );
  }
}

class _MissedSessionPromptCard extends StatelessWidget {
  const _MissedSessionPromptCard({
    required this.session,
    required this.busy,
    required this.onResolve,
  });

  final PlannedSessionModel session;
  final bool busy;
  final Future<bool> Function(String action) onResolve;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.warning.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SKIP ATAU BELUM TERCATAT?',
            style: TextStyle(
              color: t.warning,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${session.title} (${formatShortYmdDate(session.scheduledDate)}) belum memiliki aktivitas tertaut.',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: busy ? null : () => onResolve('shift'),
                child: const Text('Geser jadwal'),
              ),
              OutlinedButton(
                onPressed: busy ? null : () => onResolve('skip'),
                child: const Text('Skip sesi'),
              ),
              TextButton(
                onPressed: busy ? null : () => onResolve('ignore'),
                child: const Text('Belum sinkron'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SessionTileCard extends StatelessWidget {
  const _SessionTileCard({required this.session, this.onTap});

  final PlannedSessionModel session;
  final VoidCallback? onTap;

  static const _shortDayNames = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final isRest = session.sessionType == 'rest';
    final isStrength = session.sessionType == 'strength';
    final workoutColor = _workoutAccentColor(t, session.sessionType);

    final Color bgColor;
    final Color borderColor;
    if (isStrength) {
      bgColor = Color.alphaBlend(t.fatigue.withValues(alpha: 0.08), t.surface);
      borderColor = t.fatigue.withValues(alpha: 0.35);
    } else if (isRest) {
      bgColor = t.surface;
      borderColor = t.line.withValues(alpha: 0.6);
    } else {
      bgColor = t.surface;
      borderColor = t.line;
    }

    final parsedDate = _parseYmd(session.scheduledDate);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor),
          ),
          padding: EdgeInsets.symmetric(
            horizontal: 14,
            vertical: isRest ? 11 : 13,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 42,
                child: parsedDate != null
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            _shortDayNames[parsedDate.weekday - 1],
                            style: TextStyle(
                              color: isRest ? t.muted : workoutColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${parsedDate.day}',
                            style: AppTheme.tabularNums(
                              TextStyle(
                                color: isRest ? t.muted : t.text,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                height: 1.1,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Text(
                        formatShortYmdDate(session.scheduledDate),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: t.muted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 1,
                height: 30,
                color: isStrength ? t.fatigue.withValues(alpha: 0.25) : t.line,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isRest ? t.muted : t.text,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _buildMetadataRow(t, isRest, isStrength, workoutColor),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _buildTrailingStatus(t),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetadataRow(
    AppColorTokens t,
    bool isRest,
    bool isStrength,
    Color workoutColor,
  ) {
    if (isRest) {
      return Text(
        'Hari pemulihan',
        style: TextStyle(
          color: t.muted,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      );
    }

    if (isStrength) {
      final durationLabel = session.targetDurationSec != null &&
              session.targetDurationSec! > 0
          ? ' · ${(session.targetDurationSec! / 60).round()} mnt'
          : '';
      return Row(
        children: [
          Icon(Icons.fitness_center_rounded, size: 14, color: t.fatigue),
          const SizedBox(width: 5),
          Text(
            'STRENGTH',
            style: TextStyle(
              color: t.fatigue,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
          if (durationLabel.isNotEmpty)
            Flexible(
              child: Text(
                durationLabel,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.tabularNums(
                  TextStyle(
                    color: t.muted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      );
    }

    final primaryMetric = session.targetDistanceM != null &&
            session.targetDistanceM! > 0
        ? formatDistanceKm(session.targetDistanceM, decimals: 1)
        : (session.targetDurationSec != null && session.targetDurationSec! > 0
            ? '${(session.targetDurationSec! / 60).round()} mnt'
            : session.sessionTypeLabel);
    final paceSuffix = session.targetPaceMinSec != null
        ? ' · ${formatPace(session.targetPaceMinSec)}'
        : '';

    return Row(
      children: [
        Icon(Icons.directions_run_rounded, size: 14, color: workoutColor),
        const SizedBox(width: 5),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: primaryMetric,
                  style: AppTheme.tabularNums(
                    TextStyle(
                      color: workoutColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (paceSuffix.isNotEmpty)
                  TextSpan(
                    text: paceSuffix,
                    style: AppTheme.tabularNums(
                      TextStyle(
                        color: t.muted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildTrailingStatus(AppColorTokens t) {
    switch (session.status) {
      case 'completed':
        return Icon(Icons.check_circle_rounded, size: 18, color: t.accent);
      case 'needs_confirmation':
        return Text(
          'Konfirmasi',
          style: TextStyle(
            color: t.warning,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        );
      case 'shifted':
        return Text(
          'Digeser',
          style: TextStyle(
            color: t.pace,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        );
      case 'skipped':
        return Text(
          'Dilewati',
          style: TextStyle(
            color: t.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        );
      default:
        return Icon(
          Icons.chevron_right_rounded,
          size: 18,
          color: t.muted.withValues(alpha: 0.65),
        );
    }
  }

  DateTime? _parseYmd(String ymd) {
    if (ymd.trim().isEmpty) return null;
    return DateTime.tryParse('${ymd.trim()}T00:00:00');
  }

  Color _workoutAccentColor(AppColorTokens t, String sessionType) {
    switch (sessionType) {
      case 'strength':
        return t.fatigue;
      case 'threshold':
      case 'interval':
      case 'race':
        return t.z4;
      case 'rest':
        return t.muted;
      default:
        return t.pace;
    }
  }
}

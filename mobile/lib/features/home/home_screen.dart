import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/formatters.dart';
import 'domain/home_models.dart';
import 'presentation/home_controller.dart';
import 'presentation/widgets/activity_list_tile.dart';
import 'presentation/widgets/latest_activity_card.dart';
import 'presentation/widgets/mode_tile_card.dart';
import 'presentation/widgets/status_tiles_grid.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(homeControllerProvider.notifier).onAppResumed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final state = ref.watch(homeControllerProvider);
    final summary = state.summary;
    final missedSession = summary?.modeTile.pendingMissedSession;

    final olderActivities = state.activities.length > 1
        ? state.activities.skip(1).toList()
        : const <ActivitySummaryItem>[];
    final weekGroups = _groupActivitiesByWeek(
      allActivities: state.activities,
      olderActivities: olderActivities,
    );
    final currentWeekStart = isoWeekStartLocal(DateTime.now());
    final blockWeeklyTargetM = summary?.appMode == 'training'
        ? summary?.modeTile.block?.weeklyTargetDistanceM
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Beranda',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        actions: [
          if (state.isRefreshing)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: t.accent,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                formatRelativeSyncTime(summary?.syncStatus.lastSyncAt),
                style: TextStyle(
                  color: t.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: t.accent,
        backgroundColor: t.surface,
        onRefresh: () =>
            ref.read(homeControllerProvider.notifier).refresh(triggerSync: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            if (state.isOffline) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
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
                        'Menampilkan data cache offline. Tarik ke bawah untuk menyinkronkan.',
                        style: TextStyle(color: t.muted, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (state.errorMessage != null && summary == null) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Gagal memuat Beranda',
                        style: TextStyle(
                          color: t.hr,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        state.errorMessage!,
                        style: TextStyle(color: t.muted, fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => ref
                            .read(homeControllerProvider.notifier)
                            .refresh(triggerSync: false),
                        child: const Text('Coba lagi'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            StatusTilesGrid(
              tiles: summary?.tiles,
              tileDetails: summary?.tileDetails,
              prefs: summary?.homeTilePrefs,
            ),
            const SizedBox(height: 12),
            ModeTileCard(
              modeTile: summary?.modeTile ?? const HomeModeTile(mode: 'free'),
            ),
            if (missedSession != null) ...[
              const SizedBox(height: 12),
              _MissedSessionPromptCard(
                session: missedSession,
                busy: state.isResolvingMissed,
                onSkip: () => ref
                    .read(homeControllerProvider.notifier)
                    .resolveMissedSession(missedSession.id, 'skip'),
                onSync: () => ref
                    .read(homeControllerProvider.notifier)
                    .syncForMissedSession(),
              ),
            ],
            const SizedBox(height: 18),
            Text(
              'LARI TERBARU',
              style: TextStyle(
                color: t.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 10),
            if (state.isInitialLoading && state.activities.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (state.activities.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Belum ada aktivitas lari',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Hubungkan Intervals.icu atau impor file .fit/.tcx/.gpx/.zip melalui tab Profil untuk mulai menganalisis dampak latihan Anda.',
                        style: TextStyle(color: t.muted, fontSize: 13, height: 1.4),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => context.push('/onboarding/intervals'),
                        child: const Text('Hubungkan Data Lari'),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              LatestActivityCard(
                activity: state.activities.first,
                splits: summary?.latestActivitySplits ?? const [],
                onTap: () =>
                    context.push('/activities/${state.activities.first.id}'),
              ),
              for (final group in weekGroups) ...[
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      formatWeekRange(group.weekStart),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      (blockWeeklyTargetM != null &&
                              group.weekStart == currentWeekStart)
                          ? '${_fmtKm(group.totalDistanceM)} / ${_fmtKm(blockWeeklyTargetM)} km'
                          : '${_fmtKm(group.totalDistanceM)} km',
                      style: AppTheme.tabularNums(
                        TextStyle(
                          color: t.muted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...group.items.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ActivityListTile(
                      activity: item,
                      onTap: () => context.push('/activities/${item.id}'),
                    ),
                  ),
                ),
              ],
              if (state.hasMore) ...[
                const SizedBox(height: 6),
                OutlinedButton(
                  onPressed: state.isLoadingMore
                      ? null
                      : () => ref.read(homeControllerProvider.notifier).loadMore(),
                  child: state.isLoadingMore
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Muat lebih banyak'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  String _fmtKm(int meters) {
    final km = meters / 1000.0;
    if ((km - km.roundToDouble()).abs() < 0.05) {
      return km.round().toString();
    }
    return km.toStringAsFixed(1);
  }

  List<_WeekActivityGroup> _groupActivitiesByWeek({
    required List<ActivitySummaryItem> allActivities,
    required List<ActivitySummaryItem> olderActivities,
  }) {
    if (olderActivities.isEmpty) return const [];

    final weekTotals = <DateTime, int>{};
    for (final a in allActivities) {
      final ws = isoWeekStartLocal(a.startedAt);
      weekTotals[ws] = (weekTotals[ws] ?? 0) + a.distanceM;
    }

    final grouped = <DateTime, List<ActivitySummaryItem>>{};
    final order = <DateTime>[];
    for (final item in olderActivities) {
      final ws = isoWeekStartLocal(item.startedAt);
      if (!grouped.containsKey(ws)) {
        grouped[ws] = [];
        order.add(ws);
      }
      grouped[ws]!.add(item);
    }

    return order
        .map(
          (ws) => _WeekActivityGroup(
            weekStart: ws,
            totalDistanceM: weekTotals[ws] ?? 0,
            items: grouped[ws]!,
          ),
        )
        .toList();
  }
}

class _WeekActivityGroup {
  const _WeekActivityGroup({
    required this.weekStart,
    required this.totalDistanceM,
    required this.items,
  });

  final DateTime weekStart;
  final int totalDistanceM;
  final List<ActivitySummaryItem> items;
}

class _MissedSessionPromptCard extends StatelessWidget {
  const _MissedSessionPromptCard({
    required this.session,
    required this.busy,
    required this.onSkip,
    required this.onSync,
  });

  final PendingMissedSession session;
  final bool busy;
  final VoidCallback onSkip;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final dateLabel = formatShortYmdDate(session.scheduledDate);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: t.fatigue.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$dateLabel: ${session.title} belum ada lari. Skip, atau belum tercatat?',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: busy ? null : onSkip,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: t.surface2,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  child: const Text('Skip'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: busy ? null : onSync,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: t.surface2,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  child: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Belum tercatat'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

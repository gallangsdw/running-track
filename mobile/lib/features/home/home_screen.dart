import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_tokens.dart';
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
      ref.read(homeControllerProvider.notifier).refresh(triggerSync: false);
    }
  }

  String _modeLabel(String mode) {
    switch (mode) {
      case 'training':
        return 'Mode Training';
      case 'recovery':
        return 'Mode Recovery';
      case 'jeda':
        return 'Mode Jeda';
      default:
        return 'Mode Free';
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final state = ref.watch(homeControllerProvider);
    final summary = state.summary;
    final appMode = summary?.appMode ?? 'free';

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Running Track',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (state.isRefreshing)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: t.accent,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Chip(
              label: Text(
                _modeLabel(appMode),
                style: TextStyle(
                  color: t.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              backgroundColor: t.surface2,
              side: BorderSide(color: t.line),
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
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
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
              const SizedBox(height: 16),
            ],
            StatusTilesGrid(tiles: summary?.tiles),
            const SizedBox(height: 14),
            ModeTileCard(
              modeTile: summary?.modeTile ?? const HomeModeTile(mode: 'free'),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'AKTIVITAS TERBARU',
                  style: TextStyle(
                    color: t.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
                if (state.totalActivities > 0)
                  Text(
                    '${state.activities.length} / ${state.totalActivities}',
                    style: TextStyle(
                      color: t.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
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
                onTap: () =>
                    context.push('/activities/${state.activities.first.id}'),
              ),
              if (state.activities.length > 1) ...[
                const SizedBox(height: 12),
                ...state.activities.skip(1).map(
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
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_tokens.dart';
import 'presentation/performance_controller.dart';
import 'presentation/widgets/efficiency_trend_card.dart';
import 'presentation/widgets/personal_bests_card.dart';
import 'presentation/widgets/pmc_chart_card.dart';
import 'presentation/widgets/weekly_volume_chart_card.dart';
import 'presentation/widgets/weekly_zones_chart_card.dart';

class PerformanceScreen extends ConsumerWidget {
  const PerformanceScreen({super.key});

  static const _ranges = [
    ('4w', '4M'),
    ('3m', '3B'),
    ('6m', '6B'),
    ('1y', '1T'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final state = ref.watch(performanceControllerProvider);
    final overview = state.overview;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Performa',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        actions: [
          if (state.isRefreshing)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: t.accent,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: t.accent,
        onRefresh: () =>
            ref.read(performanceControllerProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            if (state.isOffline)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
              ),
            Wrap(
              spacing: 8,
              children: _ranges.map((item) {
                final (key, label) = item;
                final selected = state.range == key;
                return ChoiceChip(
                  label: Text(label),
                  selected: selected,
                  onSelected: (_) => ref
                      .read(performanceControllerProvider.notifier)
                      .setRange(key),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            if (state.errorMessage != null &&
                overview == null &&
                state.personalBests.isEmpty) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.errorMessage!,
                        style: TextStyle(color: t.hr, fontSize: 13.5),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => ref
                            .read(performanceControllerProvider.notifier)
                            .refresh(),
                        child: const Text('Coba lagi'),
                      ),
                    ],
                  ),
                ),
              ),
            ] else if (state.isInitialLoading && overview == null) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
            ] else ...[
              if (overview != null) ...[
                PmcChartCard(
                  current: overview.current,
                  series: overview.pmcSeries,
                ),
                const SizedBox(height: 12),
                WeeklyVolumeChartCard(weeks: overview.weeklyVolume),
                const SizedBox(height: 12),
                WeeklyZonesChartCard(weeks: overview.weeklyZones),
                const SizedBox(height: 12),
                EfficiencyTrendCard(points: overview.efficiencyTrend),
                const SizedBox(height: 12),
              ],
              PersonalBestsCard(items: state.personalBests),
            ],
          ],
        ),
      ),
    );
  }
}

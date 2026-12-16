import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/home_models.dart';

/// Kartu besar untuk aktivitas lari terbaru di Beranda (Hi-Fi Wave 1).
/// Urutan: Tanggal & Tipe Lari -> Jarak / Pace / Waktu -> Blok Dampak 5 Segmen -> Mini Bar Chart Split.
class LatestActivityCard extends StatelessWidget {
  const LatestActivityCard({
    required this.activity,
    required this.onTap,
    this.splits = const [],
    super.key,
  });

  final ActivitySummaryItem activity;
  final List<LatestActivitySplit> splits;
  final VoidCallback onTap;

  int _litSegments(String level) {
    switch (level) {
      case 'ringan':
        return 1;
      case 'sedang':
        return 2;
      case 'berat':
        return 4;
      case 'sangat_berat':
        return 5;
      default:
        return 2;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final impact = activity.impactAnalysis;
    final levelColor = impact != null
        ? t.impactLevelColor(impact.level)
        : t.muted;
    final litCount = impact != null ? _litSegments(impact.level) : 0;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Header: TANGGAL · TIPE LARI + PB / Perkiraan badges
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${formatDateShort(activity.startedAt).toUpperCase()} · ${activity.displayRunType.toUpperCase()}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: t.muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  if (activity.isEstimated)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: _PillBadge(
                        label: 'Perkiraan',
                        color: t.warning,
                        filled: false,
                      ),
                    ),
                  ...activity.pbBadges.map(
                    (pb) => Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: _PillBadge(
                        label: pb.toLowerCase() == 'pb'
                            ? 'PB'
                            : 'PB ${pb.toUpperCase()}',
                        color: t.accent,
                        textColor: t.accentInk,
                        filled: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 2. 3 Kolom Metrik: Jarak -> Pace -> Waktu (atau Durasi -> HR -> Tipe untuk Strength)
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    flex: 5,
                    child: _MetricColumn(
                      value: activity.isStrength
                          ? formatDuration(activity.movingSec)
                          : formatDistanceKm(activity.distanceM),
                      label: activity.isStrength ? 'Durasi' : 'Jarak',
                      valueStyle: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 5,
                    child: _MetricColumn(
                      value: activity.isStrength
                          ? (activity.avgHr != null
                              ? '${activity.avgHr} bpm'
                              : '—')
                          : formatPace(activity.avgPaceSec),
                      label: activity.isStrength ? 'HR Rata' : 'Pace',
                      valueStyle: TextStyle(
                        color: activity.isStrength ? t.hr : t.pace,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: _MetricColumn(
                      value: activity.isStrength
                          ? 'Strength'
                          : formatDurationClock(activity.movingSec),
                      label: activity.isStrength ? 'Tipe' : 'Waktu',
                      valueStyle: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 3. Blok Level Dampak 5 Segmen (tanpa paragraf panjang)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: t.surface2,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LEVEL DAMPAK',
                      style: TextStyle(
                        color: t.muted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      impact?.shortLevelLabel ?? 'Dampak dihitung',
                      style: TextStyle(
                        color: levelColor,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (var i = 0; i < 5; i++)
                          Container(
                            width: 22,
                            height: 4,
                            margin: EdgeInsets.only(right: i < 4 ? 4 : 0),
                            decoration: BoxDecoration(
                              color: i < litCount ? levelColor : t.line,
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            impact != null
                                ? 'Pemulihan ${formatRecoveryHours(impact.recoveryHours)}'
                                : 'Ketuk untuk lihat analisis dampak',
                            style: AppTheme.tabularNums(
                              TextStyle(color: t.muted, fontSize: 12),
                            ),
                          ),
                        ),
                        if (impact != null)
                          _PillBadge(
                            label: impact.verdictLabel,
                            color: t.pace,
                            filled: false,
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              // 4. Mini Bar Chart Split
              if (splits.isNotEmpty) ...[
                const SizedBox(height: 10),
                _MiniSplitsChart(splits: splits),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricColumn extends StatelessWidget {
  const _MetricColumn({
    required this.value,
    required this.label,
    required this.valueStyle,
  });

  final String value;
  final String label;
  final TextStyle valueStyle;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.tabularNums(valueStyle),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            color: t.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _MiniSplitsChart extends StatelessWidget {
  const _MiniSplitsChart({required this.splits});

  final List<LatestActivitySplit> splits;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final visible = splits.take(14).toList();
    final speeds = visible
        .map((s) => (s.avgPaceSec != null && s.avgPaceSec! > 0)
            ? 1000.0 / s.avgPaceSec!
            : 0.0)
        .toList();
    final validSpeeds = speeds.where((v) => v > 0).toList();
    final minSpeed = validSpeeds.isEmpty ? 1.0 : validSpeeds.reduce(math.min);
    final maxSpeed = validSpeeds.isEmpty ? 2.0 : validSpeeds.reduce(math.max);
    final span = math.max(0.15, maxSpeed - minSpeed);

    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: t.surface2,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < visible.length; i++) ...[
            Builder(
              builder: (context) {
                final sp = speeds[i];
                final norm = sp <= 0
                    ? 0.45
                    : (0.42 + ((sp - minSpeed) / span) * 0.58).clamp(0.35, 1.0);
                return Container(
                  width: 12,
                  height: 34 * norm,
                  margin: EdgeInsets.only(right: i < visible.length - 1 ? 5 : 0),
                  decoration: BoxDecoration(
                    color: t.pace,
                    borderRadius: BorderRadius.circular(4),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _PillBadge extends StatelessWidget {
  const _PillBadge({
    required this.label,
    required this.color,
    this.textColor,
    required this.filled,
  });

  final String label;
  final Color color;
  final Color? textColor;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: filled ? null : Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: filled ? (textColor ?? Colors.white) : color,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

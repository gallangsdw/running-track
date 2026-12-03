import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/home_models.dart';

/// Kartu besar untuk aktivitas lari terbaru di Beranda.
/// Urutan baca wajib: Tanggal & Tipe -> Jarak -> Pace -> Waktu -> Blok Dampak Ringkas
/// (tanpa paragraf narasi insight panjang).
class LatestActivityCard extends StatelessWidget {
  const LatestActivityCard({
    required this.activity,
    required this.onTap,
    super.key,
  });

  final ActivitySummaryItem activity;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final impact = activity.impactAnalysis;
    final levelColor = impact != null
        ? t.impactLevelColor(impact.level)
        : t.muted;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Tanggal & Tipe + Badges
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${formatDateFull(activity.startedAt)} · Lari',
                      style: TextStyle(
                        color: t.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (activity.isEstimated)
                    _SmallTag(
                      label: 'Perkiraan',
                      color: t.warning,
                    ),
                  ...activity.pbBadges.map(
                    (pb) => Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: _SmallTag(
                        label: 'PB ${pb.toUpperCase()}',
                        color: t.accent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 2. Jarak -> 3. Pace -> 4. Waktu
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Jarak',
                          style: TextStyle(
                            color: t.muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatDistanceKm(activity.distanceM),
                          style: AppTheme.tabularNums(
                            const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pace',
                          style: TextStyle(
                            color: t.muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatPace(activity.avgPaceSec),
                          style: AppTheme.tabularNums(
                            TextStyle(
                              color: t.pace,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Waktu',
                          style: TextStyle(
                            color: t.muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatDuration(activity.movingSec),
                          style: AppTheme.tabularNums(
                            const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 5. Blok Dampak Ringkas (tanpa paragraf panjang)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: t.surface2,
                  borderRadius: BorderRadius.circular(14),
                  border: Border(
                    left: BorderSide(color: levelColor, width: 4),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            impact?.levelLabel ?? 'Dampak dihitung',
                            style: TextStyle(
                              color: levelColor,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            impact != null
                                ? 'Pulih ${formatRecoveryHours(impact.recoveryHours)}'
                                : 'Ketuk untuk detail',
                            style: AppTheme.tabularNums(
                              TextStyle(color: t.muted, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (impact != null)
                      _SmallTag(
                        label: impact.verdictLabel,
                        color: t.text,
                        background: t.surface,
                      ),
                    const SizedBox(width: 6),
                    Icon(Icons.chevron_right_rounded, color: t.muted),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmallTag extends StatelessWidget {
  const _SmallTag({
    required this.label,
    required this.color,
    this.background,
  });

  final String label;
  final Color color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

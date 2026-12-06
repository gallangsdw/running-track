import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/home_models.dart';

class ActivityListTile extends StatelessWidget {
  const ActivityListTile({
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 36,
                decoration: BoxDecoration(
                  color: levelColor,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          formatDateShort(activity.startedAt),
                          style: TextStyle(
                            color: t.muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (activity.isEstimated) ...[
                          const SizedBox(width: 6),
                          Text(
                            '· Perkiraan',
                            style: TextStyle(
                              color: t.warning,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                        if (activity.pbBadges.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Text(
                            '· PB ${activity.pbBadges.first.toUpperCase()}',
                            style: TextStyle(
                              color: t.accent,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Text(
                          formatDistanceKm(activity.distanceM),
                          style: AppTheme.tabularNums(
                            const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          formatPace(activity.avgPaceSec),
                          style: AppTheme.tabularNums(
                            TextStyle(
                              color: t.pace,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          formatDuration(activity.movingSec),
                          style: AppTheme.tabularNums(
                            TextStyle(
                              color: t.muted,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (impact != null) ...[
                Text(
                  impact.levelLabel,
                  style: TextStyle(
                    color: levelColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 4),
              ],
              Icon(Icons.chevron_right_rounded, color: t.muted, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../domain/activity_detail_models.dart';
import 'zone_distribution_sheet.dart';

class ZoneDistributionCard extends StatelessWidget {
  const ZoneDistributionCard({
    required this.zoneSeconds,
    required this.isEstimated,
    this.zoneBoundaries,
    this.onConfigureZones,
    super.key,
  });

  final ZoneSeconds? zoneSeconds;
  final bool isEstimated;
  final ZoneBoundaries? zoneBoundaries;
  final VoidCallback? onConfigureZones;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final zones = zoneSeconds;
    final total = zones?.total ?? 0;
    final canOpenSheet = zones != null && total > 0;

    final content = Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isEstimated || canOpenSheet) ...[
            Row(
              children: [
                if (isEstimated)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: t.warning.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: t.warning.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      'Perkiraan (Pace)',
                      style: TextStyle(
                        color: t.warning,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                const Spacer(),
                if (canOpenSheet)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Ketuk untuk detail',
                        style: TextStyle(
                          color: t.muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: t.muted,
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (!canOpenSheet)
            Text(
              'Distribusi zona tidak tersedia.',
              style: TextStyle(color: t.muted, fontSize: 13),
            )
          else ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 10,
                child: Row(
                  children: [
                    for (var i = 0; i < 5; i++)
                      if (zones.asList[i] > 0)
                        Expanded(
                          flex: zones.asList[i],
                          child: Container(
                            margin: EdgeInsets.only(right: i < 4 ? 1.5 : 0),
                            color: t.zoneColor(i + 1),
                          ),
                        ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < 5; i++)
                  Text(
                    'Z${i + 1} ${((zones.asList[i] / total) * 100).round()}%',
                    style: AppTheme.tabularNums(
                      TextStyle(
                        color: t.muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: canOpenSheet
          ? InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => showZoneDistributionSheet(
                context,
                zoneSeconds: zones,
                isEstimated: isEstimated,
                zoneBoundaries: zoneBoundaries,
                onConfigureZones: onConfigureZones,
              ),
              child: content,
            )
          : content,
    );
  }
}

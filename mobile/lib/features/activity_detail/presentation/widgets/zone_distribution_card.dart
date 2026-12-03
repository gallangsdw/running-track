import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/activity_detail_models.dart';

class ZoneDistributionCard extends StatelessWidget {
  const ZoneDistributionCard({
    required this.zoneSeconds,
    required this.isEstimated,
    super.key,
  });

  final ZoneSeconds? zoneSeconds;
  final bool isEstimated;

  static const _zoneNames = [
    'Z1 · Santai Sekali',
    'Z2 · Aerobik Santai',
    'Z3 · Tempo / Sedang',
    'Z4 · Threshold',
    'Z5 · VO2 / Maksimal',
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final zones = zoneSeconds;
    final total = zones?.total ?? 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Distribusi 5 Zona',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
                if (isEstimated)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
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
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (zones == null || total == 0)
              Text(
                'Distribusi zona tidak tersedia.',
                style: TextStyle(color: t.muted, fontSize: 13),
              )
            else ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: SizedBox(
                  height: 12,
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
              const SizedBox(height: 14),
              for (var i = 0; i < 5; i++) ...[
                _ZoneRow(
                  color: t.zoneColor(i + 1),
                  label: _zoneNames[i],
                  seconds: zones.asList[i],
                  pct: (zones.asList[i] / total) * 100,
                ),
                if (i < 4) const SizedBox(height: 8),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _ZoneRow extends StatelessWidget {
  const _ZoneRow({
    required this.color,
    required this.label,
    required this.seconds,
    required this.pct,
  });

  final Color color;
  final String label;
  final int seconds;
  final double pct;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        Text(
          formatDuration(seconds),
          style: AppTheme.tabularNums(
            TextStyle(color: t.muted, fontSize: 12.5),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 44,
          child: Text(
            '${pct.round()}%',
            textAlign: TextAlign.end,
            style: AppTheme.tabularNums(
              const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}

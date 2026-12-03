import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/home_models.dart';

class StatusTilesGrid extends StatelessWidget {
  const StatusTilesGrid({required this.tiles, super.key});

  final HomeTiles? tiles;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    final recoveryText =
        tiles != null ? formatRecoveryHours(tiles!.recoveryHours) : '—';
    final recoveryColor = (tiles?.recoveryHours ?? 0) <= 0.5
        ? t.accent
        : (tiles!.recoveryHours >= 24 ? t.z4 : t.text);

    final readiness = tiles?.readiness;
    final readinessScoreText = readiness?.score != null
        ? '${readiness!.score}'
        : '—';
    final readinessSubText = readiness?.statusLabel ?? 'Belum tersedia';
    final readinessColor = t.readinessColor(readiness?.status);

    final load = tiles?.trainingLoad;
    final loadText = load != null
        ? '${load.todayLoad.round()} / ${load.atl.round()}'
        : '— / —';

    final sleepText =
        tiles?.sleepScore != null ? '${tiles!.sleepScore}' : '—';

    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.5,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _StatusTile(
          label: 'Recovery time',
          value: recoveryText,
          valueColor: recoveryColor,
          subtitle: 'Estimasi pulih',
        ),
        _StatusTile(
          label: 'Readiness',
          value: readinessScoreText,
          valueColor: readinessColor,
          subtitle: readinessSubText,
          showDot: readiness?.score != null,
          dotColor: readinessColor,
        ),
        _StatusTile(
          label: 'Training load',
          value: loadText,
          valueColor: t.text,
          subtitle: 'Hari ini / ATL',
        ),
        _StatusTile(
          label: 'Sleep score',
          value: sleepText,
          valueColor: tiles?.sleepScore != null ? t.pace : t.muted,
          subtitle: tiles?.sleepScore != null ? 'Kualitas tidur' : 'Tidak ada data',
        ),
      ],
    );
  }
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.subtitle,
    this.showDot = false,
    this.dotColor,
  });

  final String label;
  final String value;
  final Color valueColor;
  final String subtitle;
  final bool showDot;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: t.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.tabularNums(
                TextStyle(
                  color: valueColor,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Row(
              children: [
                if (showDot && dotColor != null) ...[
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Expanded(
                  child: Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: t.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../domain/home_models.dart';

class StatusTilesGrid extends StatelessWidget {
  const StatusTilesGrid({required this.tiles, super.key});

  final HomeTiles? tiles;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    final recoveryHours = tiles?.recoveryHours;
    final recoveryText = recoveryHours == null
        ? '—'
        : (recoveryHours <= 0.5 ? 'Pulih' : '${recoveryHours.round()} jam');
    final recoveryColor = recoveryHours == null
        ? t.muted
        : (recoveryHours <= 0.5
            ? t.accent
            : (recoveryHours >= 24 ? t.z4 : t.text));

    final readiness = tiles?.readiness;
    final readinessText =
        readiness?.score != null ? readiness!.statusLabel : '—';
    final readinessColor = t.readinessColor(readiness?.status);

    final load = tiles?.trainingLoad;
    final loadText = load != null
        ? '${load.todayLoad.round()} / ${load.atl.round()}'
        : '— / —';

    final sleepText =
        tiles?.sleepScore != null ? '${tiles!.sleepScore}' : '—';

    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.9,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _StatusTile(
          label: 'Recovery time',
          value: recoveryText,
          valueColor: recoveryColor,
        ),
        _StatusTile(
          label: 'Readiness',
          value: readinessText,
          valueColor: readinessColor,
        ),
        _StatusTile(
          label: 'Training load',
          value: loadText,
          valueColor: t.text,
        ),
        _StatusTile(
          label: 'Sleep score',
          value: sleepText,
          valueColor: tiles?.sleepScore != null ? t.text : t.muted,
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
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

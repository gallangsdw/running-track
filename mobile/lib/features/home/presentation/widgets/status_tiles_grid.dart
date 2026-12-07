import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../profile/domain/profile_models.dart';
import '../../domain/home_models.dart';

class StatusTilesGrid extends StatelessWidget {
  const StatusTilesGrid({
    required this.tiles,
    this.prefs,
    super.key,
  });

  final HomeTiles? tiles;
  final HomeTilePrefs? prefs;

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

    final tileMap = <String, Widget>{
      'recovery_hours': _StatusTile(
        label: 'Recovery time',
        value: recoveryText,
        valueColor: recoveryColor,
      ),
      'readiness': _StatusTile(
        label: 'Readiness',
        value: readinessText,
        valueColor: readinessColor,
      ),
      'training_load': _StatusTile(
        label: 'Training load',
        value: loadText,
        valueColor: t.text,
      ),
      'sleep_score': _StatusTile(
        label: 'Sleep score',
        value: sleepText,
        valueColor: tiles?.sleepScore != null ? t.text : t.muted,
      ),
    };

    final order = prefs?.order ?? HomeTilePrefs.defaultOrder;
    final visible = prefs?.visibleTiles ?? HomeTilePrefs.defaultOrder;
    final orderedTiles = <Widget>[
      for (final key in order)
        if (visible.contains(key) && tileMap.containsKey(key)) tileMap[key]!,
    ];

    final children = orderedTiles.isEmpty
        ? HomeTilePrefs.defaultOrder.map((k) => tileMap[k]!).toList()
        : orderedTiles;

    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.9,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: children,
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

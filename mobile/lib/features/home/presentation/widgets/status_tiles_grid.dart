import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../profile/domain/profile_models.dart';
import '../../domain/home_models.dart';
import 'status_tile_detail_sheet.dart';

class StatusTilesGrid extends StatelessWidget {
  const StatusTilesGrid({
    required this.tiles,
    this.tileDetails,
    this.prefs,
    super.key,
  });

  final HomeTiles? tiles;
  final HomeTileDetails? tileDetails;
  final HomeTilePrefs? prefs;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    final recoveryHours = tiles?.recoveryHours;
    final recoveryText = recoveryHours == null
        ? '—'
        : (recoveryHours <= 0.5 ? 'Pulih' : '${recoveryHours.round()} jam');
    final recoveryValueColor = recoveryHours == null
        ? t.muted
        : (recoveryHours <= 0.5
            ? t.accent
            : (recoveryHours >= 24 ? t.z4 : t.text));
    final recoveryAccent = recoveryHours == null
        ? t.muted
        : (recoveryHours <= 0.5
            ? t.accent
            : (recoveryHours >= 24 ? t.z4 : t.pace));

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
    final sleepAccent = tiles?.sleepScore != null ? t.z1 : t.muted;

    final tileMap = <String, Widget>{
      'recovery_hours': _StatusTile(
        label: 'Recovery time',
        value: recoveryText,
        valueColor: recoveryValueColor,
        accentColor: recoveryAccent,
        onTap: () => showStatusTileDetailSheet(
          context,
          kind: StatusTileKind.recovery,
          tiles: tiles,
          tileDetails: tileDetails,
        ),
      ),
      'readiness': _StatusTile(
        label: 'Readiness',
        value: readinessText,
        valueColor: readinessColor,
        accentColor: readinessColor,
        onTap: () => showStatusTileDetailSheet(
          context,
          kind: StatusTileKind.readiness,
          tiles: tiles,
          tileDetails: tileDetails,
        ),
      ),
      'training_load': _StatusTile(
        label: 'Training load',
        value: loadText,
        valueColor: t.text,
        accentColor: t.fatigue,
        onTap: () => showStatusTileDetailSheet(
          context,
          kind: StatusTileKind.trainingLoad,
          tiles: tiles,
          tileDetails: tileDetails,
        ),
      ),
      'sleep_score': _StatusTile(
        label: 'Sleep score',
        value: sleepText,
        valueColor: tiles?.sleepScore != null ? t.text : t.muted,
        accentColor: sleepAccent,
        onTap: () => showStatusTileDetailSheet(
          context,
          kind: StatusTileKind.sleep,
          tiles: tiles,
          tileDetails: tileDetails,
        ),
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
    required this.accentColor,
    required this.onTap,
  });

  final String label;
  final String value;
  final Color valueColor;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final startAlpha = isDark ? 0.28 : 0.20;
    final endAlpha = isDark ? 0.12 : 0.08;
    final borderAlpha = isDark ? 0.45 : 0.38;

    final decoration = BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: Color.alphaBlend(
          accentColor.withValues(alpha: borderAlpha),
          t.line,
        ),
        width: 1,
      ),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.alphaBlend(accentColor.withValues(alpha: startAlpha), t.surface),
          Color.alphaBlend(accentColor.withValues(alpha: endAlpha), t.surface),
        ],
      ),
    );

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: decoration,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: t.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.info_outline_rounded,
                      size: 14,
                      color: t.muted,
                    ),
                  ],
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
        ),
      ),
    );
  }
}

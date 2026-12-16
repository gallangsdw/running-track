import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../profile/domain/profile_models.dart';
import '../../domain/home_models.dart';
import 'status_tile_detail_sheet.dart';

const _solidGreen = Color(0xFF15803D);
const _solidBlue = Color(0xFF1D4ED8);
const _solidOrange = Color(0xFFC2410C);
const _solidAmber = Color(0xFFB45309);
const _solidRed = Color(0xFFB91C1C);
const _solidPurple = Color(0xFF6D28D9);
const _solidTealBlue = Color(0xFF0369A1);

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
    final recoveryHours = tiles?.recoveryHours;
    final recoveryText = recoveryHours == null
        ? '—'
        : (recoveryHours <= 0.5 ? 'Pulih' : '${recoveryHours.round()} jam');
    final Color? recoverySolidColor = recoveryHours == null
        ? null
        : (recoveryHours <= 0.5
            ? _solidGreen
            : (recoveryHours >= 24 ? _solidOrange : _solidBlue));

    final readiness = tiles?.readiness;
    final readinessText =
        readiness?.score != null ? readiness!.statusLabel : '—';
    final Color? readinessSolidColor =
        readiness == null || readiness.score == null
            ? null
            : switch (readiness.status?.toLowerCase()) {
                'optimal' => _solidGreen,
                'cukup' || 'moderate' => _solidAmber,
                'perlu_pulih' || 'low' => _solidRed,
                _ => null,
              };

    final load = tiles?.trainingLoad;
    final loadText = load != null
        ? '${load.todayLoad.round()} / ${load.atl.round()}'
        : '— / —';
    final Color? loadSolidColor = load != null ? _solidPurple : null;

    final sleepText =
        tiles?.sleepScore != null ? '${tiles!.sleepScore}' : '—';
    final Color? sleepSolidColor =
        tiles?.sleepScore != null ? _solidTealBlue : null;

    final tileMap = <String, Widget>{
      'recovery_hours': _StatusTile(
        label: 'Recovery time',
        value: recoveryText,
        solidColor: recoverySolidColor,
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
        solidColor: readinessSolidColor,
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
        solidColor: loadSolidColor,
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
        solidColor: sleepSolidColor,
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
    required this.solidColor,
    required this.onTap,
  });

  final String label;
  final String value;
  final Color? solidColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hasData = solidColor != null;
    final backgroundColor = solidColor ?? t.surface2;
    final borderColor =
        hasData ? Colors.white.withValues(alpha: 0.16) : t.line;
    final labelColor =
        hasData ? Colors.white.withValues(alpha: 0.88) : t.muted;
    final valueColor = hasData ? Colors.white : t.muted;

    final decoration = BoxDecoration(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: borderColor,
        width: 1,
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
                          color: labelColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.info_outline_rounded,
                      size: 14,
                      color: labelColor,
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

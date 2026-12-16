import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../profile/domain/profile_models.dart';
import '../../domain/home_models.dart';
import 'status_tile_detail_sheet.dart';

const _gradGreen = [Color(0xFF15803D), Color(0xFF0F5132)];
const _gradBlue = [Color(0xFF2563EB), Color(0xFF1E3A8A)];
const _gradOrange = [Color(0xFFC2410C), Color(0xFF7C2D12)];
const _gradAmber = [Color(0xFFB45309), Color(0xFF78350F)];
const _gradRed = [Color(0xFFB91C1C), Color(0xFF7F1D1D)];
const _gradPurple = [Color(0xFF7C3AED), Color(0xFF4C1D95)];
const _gradTealBlue = [Color(0xFF0369A1), Color(0xFF0C4A6E)];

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
    final List<Color>? recoveryGradient = recoveryHours == null
        ? null
        : (recoveryHours <= 0.5
            ? _gradGreen
            : (recoveryHours >= 24 ? _gradOrange : _gradBlue));

    final readiness = tiles?.readiness;
    final readinessText =
        readiness?.score != null ? readiness!.statusLabel : '—';
    final List<Color>? readinessGradient =
        readiness == null || readiness.score == null
            ? null
            : switch (readiness.status?.toLowerCase()) {
                'optimal' => _gradGreen,
                'cukup' || 'moderate' => _gradAmber,
                'perlu_pulih' || 'low' => _gradRed,
                _ => null,
              };

    final load = tiles?.trainingLoad;
    final loadText = load != null
        ? '${load.todayLoad.round()} / ${load.atl.round()}'
        : '— / —';
    final List<Color>? loadGradient = load != null ? _gradPurple : null;

    final sleepText =
        tiles?.sleepScore != null ? '${tiles!.sleepScore}' : '—';
    final List<Color>? sleepGradient =
        tiles?.sleepScore != null ? _gradTealBlue : null;

    final tileMap = <String, Widget>{
      'recovery_hours': _StatusTile(
        label: 'Recovery time',
        value: recoveryText,
        icon: Icons.battery_charging_full_rounded,
        gradientColors: recoveryGradient,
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
        icon: Icons.bolt_rounded,
        gradientColors: readinessGradient,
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
        icon: Icons.local_fire_department_rounded,
        gradientColors: loadGradient,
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
        icon: Icons.bedtime_rounded,
        gradientColors: sleepGradient,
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
    required this.icon,
    required this.gradientColors,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final List<Color>? gradientColors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hasData = gradientColors != null;
    final borderColor =
        hasData ? Colors.white.withValues(alpha: 0.18) : t.line;
    final labelColor =
        hasData ? Colors.white.withValues(alpha: 0.88) : t.muted;
    final valueColor = hasData ? Colors.white : t.muted;

    final decoration = BoxDecoration(
      color: hasData ? null : t.surface2,
      gradient: hasData
          ? LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: gradientColors!,
            )
          : null,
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
          child: Stack(
            children: [
              Positioned(
                right: -6,
                bottom: -8,
                child: IgnorePointer(
                  child: Icon(
                    icon,
                    size: 52,
                    color: hasData
                        ? Colors.white.withValues(alpha: 0.10)
                        : t.muted.withValues(alpha: 0.06),
                  ),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
            ],
          ),
        ),
      ),
    );
  }
}

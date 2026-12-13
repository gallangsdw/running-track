import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/activity_detail_models.dart';

Future<void> showZoneDistributionSheet(
  BuildContext context, {
  required ZoneSeconds zoneSeconds,
  required bool isEstimated,
  ZoneBoundaries? zoneBoundaries,
  VoidCallback? onConfigureZones,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => ZoneDistributionSheet(
      zoneSeconds: zoneSeconds,
      isEstimated: isEstimated,
      zoneBoundaries: zoneBoundaries,
      onConfigureZones: onConfigureZones,
    ),
  );
}

class _ZoneMeta {
  const _ZoneMeta({
    required this.key,
    required this.code,
    required this.zoneNumber,
    required this.title,
    required this.description,
  });

  final String key;
  final String code;
  final int zoneNumber;
  final String title;
  final String description;
}

const _fiveZoneMetaList = [
  _ZoneMeta(
    key: 'z1',
    code: 'Z1',
    zoneNumber: 1,
    title: 'Pemulihan',
    description: 'Pemulihan aktif, sirkulasi darah, & lari sangat santai.',
  ),
  _ZoneMeta(
    key: 'z2',
    code: 'Z2',
    zoneNumber: 2,
    title: 'Aerobik',
    description: 'Fondasi daya tahan, efisiensi lemak, & kapasitas aerobik.',
  ),
  _ZoneMeta(
    key: 'z3',
    code: 'Z3',
    zoneNumber: 3,
    title: 'Tempo',
    description: 'Daya tahan kecepatan & ritme lari menengah.',
  ),
  _ZoneMeta(
    key: 'z4',
    code: 'Z4',
    zoneNumber: 4,
    title: 'Threshold',
    description: 'Meningkatkan ambang laktat & ketahanan pace cepat.',
  ),
  _ZoneMeta(
    key: 'z5',
    code: 'Z5',
    zoneNumber: 5,
    title: 'VO2 Max',
    description: 'Kapasitas oksigen puncak & kekuatan kecepatan tinggi.',
  ),
];

const _sevenZoneMetaList = [
  _ZoneMeta(
    key: 'z1',
    code: 'Z1',
    zoneNumber: 1,
    title: 'Pemulihan',
    description: 'Pemulihan aktif, sirkulasi darah, & lari sangat santai.',
  ),
  _ZoneMeta(
    key: 'z2',
    code: 'Z2',
    zoneNumber: 2,
    title: 'Aerobik',
    description: 'Fondasi daya tahan, efisiensi lemak, & kapasitas aerobik.',
  ),
  _ZoneMeta(
    key: 'z3',
    code: 'Z3',
    zoneNumber: 3,
    title: 'Tempo',
    description: 'Daya tahan kecepatan & ritme lari menengah.',
  ),
  _ZoneMeta(
    key: 'z4',
    code: 'Z4',
    zoneNumber: 4,
    title: 'Sub-Threshold',
    description: 'Mendekati ambang laktat dengan kontrol napas stabil.',
  ),
  _ZoneMeta(
    key: 'z5a',
    code: 'Z5a',
    zoneNumber: 5,
    title: 'Super-Threshold',
    description: 'Di sekitar LTHR; mengasah ketahanan pace lomba 10K–HM.',
  ),
  _ZoneMeta(
    key: 'z5b',
    code: 'Z5b',
    zoneNumber: 5,
    title: 'VO2 Max',
    description: 'Kapasitas oksigen puncak & kekuatan interval cepat.',
  ),
  _ZoneMeta(
    key: 'z5c',
    code: 'Z5c',
    zoneNumber: 5,
    title: 'Anaerobik',
    description: 'Sprint & kapasitas anaerobik intensitas maksimal.',
  ),
];

class ZoneDistributionSheet extends StatelessWidget {
  const ZoneDistributionSheet({
    required this.zoneSeconds,
    required this.isEstimated,
    this.zoneBoundaries,
    this.onConfigureZones,
    super.key,
  });

  final ZoneSeconds zoneSeconds;
  final bool isEstimated;
  final ZoneBoundaries? zoneBoundaries;
  final VoidCallback? onConfigureZones;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final boundaries = zoneBoundaries;
    final useHrMode = !isEstimated && boundaries?.model == 'hr_zones';
    final useSevenZones = useHrMode && (boundaries?.hasSevenHrZones ?? false);
    final metaList = useSevenZones ? _sevenZoneMetaList : _fiveZoneMetaList;
    final total = zoneSeconds.total;

    final String sourceLabel;
    final Color sourceColor;
    final Color? sourceBorderColor;

    if (useHrMode) {
      sourceLabel = boundaries?.hrMethod == 'karvonen_hrr'
          ? 'Berbasis HR (Karvonen)'
          : 'Berbasis HR (% LTHR)';
      sourceColor = t.accent;
      sourceBorderColor = t.accent.withValues(alpha: 0.45);
    } else if (isEstimated) {
      sourceLabel = 'Perkiraan (Pace)';
      sourceColor = t.warning;
      sourceBorderColor = t.warning.withValues(alpha: 0.45);
    } else if (boundaries != null) {
      sourceLabel = 'Berbasis Pace';
      sourceColor = t.text;
      sourceBorderColor = t.line;
    } else {
      sourceLabel = '';
      sourceColor = t.muted;
      sourceBorderColor = null;
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                useSevenZones
                    ? 'Detail Distribusi 7 Zona'
                    : 'Detail Distribusi 5 Zona',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (sourceLabel.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: useHrMode || isEstimated
                            ? sourceColor.withValues(alpha: 0.14)
                            : t.surface2,
                        borderRadius: BorderRadius.circular(999),
                        border: sourceBorderColor != null
                            ? Border.all(color: sourceBorderColor)
                            : null,
                      ),
                      child: Text(
                        sourceLabel,
                        style: TextStyle(
                          color: sourceColor,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (useHrMode && boundaries?.lthr != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: t.surface2,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: t.line),
                        ),
                        child: Text(
                          'LTHR ${boundaries!.lthr} bpm',
                          style: AppTheme.tabularNums(
                            TextStyle(
                              color: t.muted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              for (var i = 0; i < metaList.length; i++) ...[
                _ZoneDetailRow(
                  meta: metaList[i],
                  seconds: zoneSeconds.secondsFor(metaList[i].key),
                  totalSeconds: total,
                  rangeLabel: _resolveRangeLabel(
                    zoneKey: metaList[i].key,
                    boundaries: boundaries,
                    useHrMode: useHrMode,
                  ),
                  zoneColor: _resolveZoneColor(t, metaList[i]),
                ),
                if (i < metaList.length - 1) const SizedBox(height: 12),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    onConfigureZones?.call();
                  },
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Atur zona'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _resolveZoneColor(AppColorTokens t, _ZoneMeta meta) {
    switch (meta.key) {
      case 'z5a':
        return t.z5.withValues(alpha: 0.65);
      case 'z5b':
        return t.z5.withValues(alpha: 0.85);
      case 'z5c':
        return t.z5;
      default:
        return t.zoneColor(meta.zoneNumber);
    }
  }

  String? _resolveRangeLabel({
    required String zoneKey,
    required ZoneBoundaries? boundaries,
    required bool useHrMode,
  }) {
    if (boundaries == null) return null;

    if (useHrMode) {
      final hr = boundaries.hrZoneFor(zoneKey);
      if (hr == null) return null;
      return _formatHrRange(hr);
    }

    final pace = boundaries.paceZoneFor(zoneKey);
    if (pace == null) return null;
    return _formatPaceRange(pace);
  }

  String? _formatHrRange(HrZoneBoundary hr) {
    final max = hr.maxHr;
    if (hr.minHr <= 0 && max != null) {
      return '≤ $max bpm';
    }
    if (max == null && hr.minHr > 0) {
      return '≥ ${hr.minHr} bpm';
    }
    if (hr.minHr > 0 && max != null) {
      return '${hr.minHr}–$max bpm';
    }
    return null;
  }

  String? _formatPaceRange(PaceZoneBoundary pace) {
    final minP = pace.minPaceSecPerKm;
    final maxP = pace.maxPaceSecPerKm;
    if (minP != null && maxP == null) {
      return '≥ ${formatPace(minP, includeUnit: false)} /km';
    }
    if (minP == null && maxP != null) {
      return '≤ ${formatPace(maxP, includeUnit: false)} /km';
    }
    if (minP != null && maxP != null) {
      return '${formatPace(minP, includeUnit: false)}–${formatPace(maxP, includeUnit: false)} /km';
    }
    return null;
  }
}

class _ZoneDetailRow extends StatelessWidget {
  const _ZoneDetailRow({
    required this.meta,
    required this.seconds,
    required this.totalSeconds,
    required this.zoneColor,
    this.rangeLabel,
  });

  final _ZoneMeta meta;
  final int seconds;
  final int totalSeconds;
  final Color zoneColor;
  final String? rangeLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pct = totalSeconds > 0 ? ((seconds / totalSeconds) * 100).round() : 0;
    final widthFactor =
        totalSeconds > 0 ? (seconds / totalSeconds).clamp(0.0, 1.0) : 0.0;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.surface2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  color: zoneColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${meta.code} · ${meta.title}',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (rangeLabel != null)
                          Text(
                            rangeLabel!,
                            style: AppTheme.tabularNums(
                              TextStyle(
                                color: t.muted,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      meta.description,
                      style: TextStyle(
                        color: t.muted,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatDurationClock(seconds),
                    style: AppTheme.tabularNums(
                      const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    '$pct%',
                    style: AppTheme.tabularNums(
                      TextStyle(
                        color: t.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 6,
              width: double.infinity,
              color: t.line.withValues(alpha: 0.45),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: widthFactor,
                child: Container(color: zoneColor),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

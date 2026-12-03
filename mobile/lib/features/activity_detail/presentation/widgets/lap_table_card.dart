import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/activity_detail_models.dart';

class LapTableCard extends StatelessWidget {
  const LapTableCard({required this.laps, super.key});

  final List<ActivityLap> laps;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tabel Lap / Split',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 320),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _HeaderCell('Lap', width: 38, align: TextAlign.left),
                        _HeaderCell('Jarak', width: 64),
                        _HeaderCell('Waktu', width: 62),
                        _HeaderCell('Pace', width: 68),
                        _HeaderCell('HR', width: 46),
                        _HeaderCell('Elev', width: 52),
                        _HeaderCell('SPM', width: 44),
                      ],
                    ),
                    Divider(color: t.line, height: 14),
                    ...laps.map((lap) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            _DataCell(
                              '${lap.lapIndex}',
                              width: 38,
                              align: TextAlign.left,
                              color: t.muted,
                            ),
                            _DataCell(
                              formatDistanceNumber(lap.distanceM, decimals: 2),
                              width: 64,
                            ),
                            _DataCell(
                              formatDurationClock(lap.durationSec),
                              width: 62,
                              color: t.muted,
                            ),
                            _DataCell(
                              formatPace(lap.avgPaceSec, includeUnit: false),
                              width: 68,
                              color: t.pace,
                              bold: true,
                            ),
                            _DataCell(
                              lap.avgHr != null ? '${lap.avgHr}' : '—',
                              width: 46,
                              color: lap.avgHr != null ? t.hr : t.muted,
                            ),
                            _DataCell(
                              lap.elevGainM != null
                                  ? '+${lap.elevGainM}'
                                  : '—',
                              width: 52,
                              color: t.muted,
                            ),
                            _DataCell(
                              lap.avgCadence != null
                                  ? '${lap.avgCadence}'
                                  : '—',
                              width: 44,
                              color: t.muted,
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell(
    this.text, {
    required this.width,
    this.align = TextAlign.right,
  });

  final String text;
  final double width;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SizedBox(
      width: width,
      child: Text(
        text,
        textAlign: align,
        style: TextStyle(
          color: t.muted,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _DataCell extends StatelessWidget {
  const _DataCell(
    this.text, {
    required this.width,
    this.align = TextAlign.right,
    this.color,
    this.bold = false,
  });

  final String text;
  final double width;
  final TextAlign align;
  final Color? color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Text(
        text,
        textAlign: align,
        style: AppTheme.tabularNums(
          TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

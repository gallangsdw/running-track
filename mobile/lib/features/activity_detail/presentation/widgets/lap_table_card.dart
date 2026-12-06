import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/activity_detail_models.dart';

class LapTableCard extends StatefulWidget {
  const LapTableCard({required this.laps, super.key});

  final List<ActivityLap> laps;

  @override
  State<LapTableCard> createState() => _LapTableCardState();
}

class _LapTableCardState extends State<LapTableCard> {
  static const int _collapsedLimit = 5;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hasExtra = widget.laps.length > _collapsedLimit;
    final visibleLaps = _expanded || !hasExtra
        ? widget.laps
        : widget.laps.take(_collapsedLimit).toList();
    final hiddenCount = widget.laps.length - _collapsedLimit;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 320),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: const [
                    _HeaderCell('Lap', width: 34, align: TextAlign.left),
                    _HeaderCell('Jarak', width: 58),
                    _HeaderCell('Pace', width: 62),
                    _HeaderCell('HR', width: 46),
                    _HeaderCell('Cad', width: 46),
                    _HeaderCell('Elev', width: 52),
                  ],
                ),
                Divider(color: t.line, height: 14),
                ...visibleLaps.map((lap) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        _DataCell(
                          '${lap.lapIndex}',
                          width: 34,
                          align: TextAlign.left,
                          color: t.muted,
                        ),
                        _DataCell(
                          formatDistanceNumber(lap.distanceM, decimals: 1),
                          width: 58,
                        ),
                        _DataCell(
                          formatPace(lap.avgPaceSec, includeUnit: false),
                          width: 62,
                          color: t.pace,
                          bold: true,
                        ),
                        _DataCell(
                          lap.avgHr != null ? '${lap.avgHr}' : '—',
                          width: 46,
                          color: lap.avgHr != null ? t.hr : t.muted,
                        ),
                        _DataCell(
                          lap.avgCadence != null ? '${lap.avgCadence}' : '—',
                          width: 46,
                          color: t.muted,
                        ),
                        _DataCell(
                          lap.elevGainM != null
                              ? (lap.elevGainM! >= 0
                                  ? '+${lap.elevGainM}'
                                  : '${lap.elevGainM}')
                              : '—',
                          width: 52,
                          color: t.muted,
                        ),
                      ],
                    ),
                  );
                }),
                if (hasExtra) ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          _DataCell(
                            _expanded ? '▴' : '…',
                            width: 34,
                            align: TextAlign.left,
                            color: t.muted,
                          ),
                          SizedBox(
                            width: 264,
                            child: Text(
                              _expanded
                                  ? 'Lipat kembali'
                                  : '$hiddenCount lap',
                              style: TextStyle(
                                color: t.muted,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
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

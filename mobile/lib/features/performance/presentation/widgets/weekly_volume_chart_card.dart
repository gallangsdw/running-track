import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/performance_models.dart';

class WeeklyVolumeChartCard extends StatefulWidget {
  const WeeklyVolumeChartCard({required this.weeks, super.key});

  final List<WeeklyVolumeItem> weeks;

  @override
  State<WeeklyVolumeChartCard> createState() => _WeeklyVolumeChartCardState();
}

class _WeeklyVolumeChartCardState extends State<WeeklyVolumeChartCard> {
  bool _showHours = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final totalDistanceM =
        widget.weeks.fold<int>(0, (s, w) => s + w.distanceM);
    final totalDurationSec =
        widget.weeks.fold<int>(0, (s, w) => s + w.durationSec);
    final avgWeeklyKm = widget.weeks.isEmpty
        ? 0.0
        : (totalDistanceM / 1000.0) / widget.weeks.length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'VOLUME MINGGUAN',
                    style: TextStyle(
                      color: t.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  segments: const [
                    ButtonSegment(value: false, label: Text('km')),
                    ButtonSegment(value: true, label: Text('jam')),
                  ],
                  selected: {_showHours},
                  onSelectionChanged: (set) {
                    setState(() => _showHours = set.first);
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _showHours
                  ? 'Total ${(totalDurationSec / 3600.0).toStringAsFixed(1)} jam · ${widget.weeks.length} mgg'
                  : 'Total ${formatDistanceKm(totalDistanceM, decimals: 1)} · Rata ${avgWeeklyKm.toStringAsFixed(1)} km/mgg',
              style: AppTheme.tabularNums(
                const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 14),
            if (widget.weeks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Belum ada riwayat volume mingguan pada rentang ini.',
                  style: TextStyle(color: t.muted, fontSize: 13),
                ),
              )
            else
              SizedBox(
                height: 120,
                width: double.infinity,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _WeeklyVolumePainter(
                      weeks: widget.weeks,
                      showHours: _showHours,
                      barColor: t.pace,
                      lineColor: t.line,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WeeklyVolumePainter extends CustomPainter {
  const _WeeklyVolumePainter({
    required this.weeks,
    required this.showHours,
    required this.barColor,
    required this.lineColor,
  });

  final List<WeeklyVolumeItem> weeks;
  final bool showHours;
  final Color barColor;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (weeks.isEmpty) return;

    final values = weeks
        .map((w) => showHours ? w.durationSec / 3600.0 : w.distanceM / 1000.0)
        .toList();
    final maxVal = math.max(1.0, values.reduce(math.max));

    canvas.drawLine(
      Offset(0, size.height - 1),
      Offset(size.width, size.height - 1),
      Paint()
        ..color = lineColor
        ..strokeWidth = 1,
    );

    final slotWidth = size.width / weeks.length;
    final barWidth = math.max(4.0, slotWidth * 0.62);
    final paint = Paint()..color = barColor;

    for (var i = 0; i < values.length; i++) {
      final h = ((values[i] / maxVal) * (size.height - 8)).clamp(2.0, size.height);
      final left = i * slotWidth + (slotWidth - barWidth) / 2;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, size.height - h, barWidth, h),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WeeklyVolumePainter oldDelegate) {
    return oldDelegate.weeks != weeks ||
        oldDelegate.showHours != showHours ||
        oldDelegate.barColor != barColor;
  }
}

import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/performance_models.dart';

class PmcChartCard extends StatefulWidget {
  const PmcChartCard({
    required this.current,
    required this.series,
    super.key,
  });

  final PmcCurrentSummary current;
  final List<PmcPoint> series;

  @override
  State<PmcChartCard> createState() => _PmcChartCardState();
}

class _PmcChartCardState extends State<PmcChartCard> {
  final ValueNotifier<int?> _activeIndex = ValueNotifier<int?>(null);

  @override
  void dispose() {
    _activeIndex.dispose();
    super.dispose();
  }

  void _updateScrubber(double localX, double width) {
    final len = widget.series.length;
    if (len == 0 || width <= 0) return;
    final ratio = (localX / width).clamp(0.0, 1.0);
    final idx = (ratio * (len - 1)).round().clamp(0, len - 1);
    if (_activeIndex.value != idx) {
      _activeIndex.value = idx;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final formColor = _formStatusColor(t, widget.current.formStatus);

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
                    'KURVA KEBUGARAN (CTL / ATL / TSB)',
                    style: TextStyle(
                      color: t.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: formColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: formColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    widget.current.formLabel,
                    style: TextStyle(
                      color: formColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ValueListenableBuilder<int?>(
              valueListenable: _activeIndex,
              builder: (context, idx, _) {
                final point =
                    (idx != null && idx >= 0 && idx < widget.series.length)
                        ? widget.series[idx]
                        : null;
                final ctl = point?.ctl ?? widget.current.ctl;
                final atl = point?.atl ?? widget.current.atl;
                final tsb = point?.tsb ?? widget.current.tsb;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (point != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          formatShortYmdDate(point.date),
                          style: TextStyle(
                            color: t.muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: _MetricChip(
                            label: 'Fitness (CTL)',
                            value: ctl.toStringAsFixed(1),
                            color: t.accent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _MetricChip(
                            label: 'Fatigue (ATL)',
                            value: atl.toStringAsFixed(1),
                            color: t.fatigue,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _MetricChip(
                            label: 'Form (TSB)',
                            value:
                                '${tsb >= 0 ? '+' : ''}${tsb.toStringAsFixed(1)}',
                            color: t.pace,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            if (widget.series.length < 2)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'Belum cukup data harian untuk menggambar kurva CTL/ATL/TSB.',
                  style: TextStyle(color: t.muted, fontSize: 13),
                ),
              )
            else ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) =>
                        _updateScrubber(d.localPosition.dx, constraints.maxWidth),
                    onHorizontalDragStart: (d) =>
                        _updateScrubber(d.localPosition.dx, constraints.maxWidth),
                    onHorizontalDragUpdate: (d) =>
                        _updateScrubber(d.localPosition.dx, constraints.maxWidth),
                    onHorizontalDragEnd: (_) => _activeIndex.value = null,
                    child: SizedBox(
                      height: 168,
                      width: double.infinity,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _PmcChartPainter(
                            series: widget.series,
                            activeIndex: _activeIndex,
                            tokens: t,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  _LegendDot(color: t.accent, label: 'CTL'),
                  _LegendDot(color: t.fatigue, label: 'ATL'),
                  _LegendDot(color: t.pace, label: 'TSB'),
                  _LegendDot(
                    color: t.accent.withValues(alpha: 0.35),
                    label: 'Zona Optimal (-10..+5)',
                    isBand: true,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _formStatusColor(AppColorTokens t, String status) {
    switch (status) {
      case 'fresh':
      case 'segar':
        return t.pace;
      case 'fatigued':
      case 'lelah':
        return t.hr;
      default:
        return t.accent;
    }
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: t.surface2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: t.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: t.muted,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTheme.tabularNums(
              TextStyle(
                color: color,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    this.isBand = false,
  });

  final Color color;
  final String label;
  final bool isBand;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: isBand ? 14 : 8,
          height: isBand ? 8 : 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(isBand ? 3 : 99),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            color: t.muted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _PmcChartPainter extends CustomPainter {
  _PmcChartPainter({
    required this.series,
    required this.activeIndex,
    required this.tokens,
  }) : super(repaint: activeIndex);

  final List<PmcPoint> series;
  final ValueNotifier<int?> activeIndex;
  final AppColorTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    if (series.length < 2) return;

    var minVal = -15.0;
    var maxVal = 15.0;
    for (final p in series) {
      minVal = math.min(minVal, math.min(p.tsb, math.min(p.ctl, p.atl)));
      maxVal = math.max(maxVal, math.max(p.tsb, math.max(p.ctl, p.atl)));
    }
    final pad = math.max(5.0, (maxVal - minVal) * 0.12);
    minVal -= pad;
    maxVal += pad;
    final range = (maxVal - minVal).abs() < 1e-3 ? 1.0 : (maxVal - minVal);

    double yFor(double val) =>
        size.height - ((val - minVal) / range) * size.height;

    double xFor(int idx) => (idx / (series.length - 1)) * size.width;

    // Zona Optimal band (TSB -10 .. +5)
    final bandTop = yFor(5.0).clamp(0.0, size.height);
    final bandBottom = yFor(-10.0).clamp(0.0, size.height);
    if (bandBottom > bandTop) {
      canvas.drawRect(
        Rect.fromLTRB(0, bandTop, size.width, bandBottom),
        Paint()..color = tokens.accent.withValues(alpha: 0.10),
      );
    }

    // Zero baseline
    final zeroY = yFor(0.0).clamp(0.0, size.height);
    canvas.drawLine(
      Offset(0, zeroY),
      Offset(size.width, zeroY),
      Paint()
        ..color = tokens.line
        ..strokeWidth = 1,
    );

    void drawLine(double Function(PmcPoint) selector, Color color, double width) {
      final path = Path();
      for (var i = 0; i < series.length; i++) {
        final pt = Offset(xFor(i), yFor(selector(series[i])));
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    drawLine((p) => p.tsb, tokens.pace, 1.8);
    drawLine((p) => p.atl, tokens.fatigue, 2.0);
    drawLine((p) => p.ctl, tokens.accent, 2.4);

    final idx = activeIndex.value;
    if (idx != null && idx >= 0 && idx < series.length) {
      final sx = xFor(idx);
      canvas.drawLine(
        Offset(sx, 0),
        Offset(sx, size.height),
        Paint()
          ..color = tokens.text.withValues(alpha: 0.45)
          ..strokeWidth = 1.2,
      );
      final p = series[idx];
      for (final item in [
        (p.ctl, tokens.accent),
        (p.atl, tokens.fatigue),
        (p.tsb, tokens.pace),
      ]) {
        canvas.drawCircle(
          Offset(sx, yFor(item.$1)),
          4,
          Paint()..color = item.$2,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PmcChartPainter oldDelegate) {
    return oldDelegate.series != series || oldDelegate.tokens != tokens;
  }
}

import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../home/domain/home_models.dart';
import '../../domain/activity_detail_models.dart';

class ActivityInteractiveChart extends StatefulWidget {
  const ActivityInteractiveChart({
    required this.stream,
    required this.activeIndex,
    this.targetPaceMinSec,
    this.targetPaceMaxSec,
    this.driftAnnotation,
    super.key,
  });

  final ActivityStream stream;
  final ValueNotifier<int?> activeIndex;
  final int? targetPaceMinSec;
  final int? targetPaceMaxSec;
  final DriftAnnotation? driftAnnotation;

  @override
  State<ActivityInteractiveChart> createState() =>
      _ActivityInteractiveChartState();
}

class _ActivityInteractiveChartState extends State<ActivityInteractiveChart> {
  static const double _chartHeight = 224;
  static const EdgeInsets _padding = EdgeInsets.fromLTRB(8, 16, 8, 22);

  late _PreparedSeries _prepared;
  int? _lastHapticBoundary;

  @override
  void initState() {
    super.initState();
    _prepared = _PreparedSeries.fromStream(
      widget.stream,
      targetPaceMinSec: widget.targetPaceMinSec,
      targetPaceMaxSec: widget.targetPaceMaxSec,
      driftAnnotation: widget.driftAnnotation,
    );
  }

  @override
  void didUpdateWidget(covariant ActivityInteractiveChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stream != widget.stream ||
        oldWidget.targetPaceMinSec != widget.targetPaceMinSec ||
        oldWidget.targetPaceMaxSec != widget.targetPaceMaxSec ||
        oldWidget.driftAnnotation != widget.driftAnnotation) {
      _prepared = _PreparedSeries.fromStream(
        widget.stream,
        targetPaceMinSec: widget.targetPaceMinSec,
        targetPaceMaxSec: widget.targetPaceMaxSec,
        driftAnnotation: widget.driftAnnotation,
      );
      _lastHapticBoundary = null;
    }
  }

  void _updateIndexFromLocalX(double dx, double width) {
    final count = _prepared.count;
    if (count < 2) return;

    final plotLeft = _padding.left;
    final plotWidth = math.max(1.0, width - _padding.left - _padding.right);
    final t = ((dx - plotLeft) / plotWidth).clamp(0.0, 1.0);
    final idx = (t * (count - 1)).round().clamp(0, count - 1);

    if (widget.activeIndex.value != idx) {
      widget.activeIndex.value = idx;
      _maybeTriggerBoundaryHaptic(idx);
    }
  }

  void _maybeTriggerBoundaryHaptic(int idx) {
    final kmBucket = _prepared.cumulativeKmAt(idx).floor();
    final nearDrift = _prepared.driftIndex != null &&
        (idx - _prepared.driftIndex!).abs() <= 2;
    final boundaryKey = nearDrift ? -1000 : kmBucket;

    if (_lastHapticBoundary != null && _lastHapticBoundary != boundaryKey) {
      if (kmBucket > 0 || nearDrift) {
        HapticFeedback.selectionClick();
      }
    }
    _lastHapticBoundary = boundaryKey;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    if (_prepared.count < 2) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.show_chart_rounded, color: t.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Data grafik stream tidak tersedia untuk aktivitas ini.',
                  style: TextStyle(color: t.muted, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _LegendDot(color: t.pace, label: 'Pace'),
                if (_prepared.hasHr) ...[
                  const SizedBox(width: 12),
                  _LegendDot(color: t.hr, label: 'HR'),
                ],
                const SizedBox(width: 12),
                _LegendDot(color: t.elev, label: 'Elevasi'),
                if (widget.targetPaceMinSec != null) ...[
                  const SizedBox(width: 12),
                  _LegendDot(color: t.accent, label: 'Target'),
                ],
                const Spacer(),
                Text(
                  'Geser grafik',
                  style: TextStyle(color: t.muted, fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) =>
                      _updateIndexFromLocalX(d.localPosition.dx, width),
                  onDoubleTap: () {
                    widget.activeIndex.value = null;
                    _lastHapticBoundary = null;
                  },
                  onHorizontalDragStart: (d) =>
                      _updateIndexFromLocalX(d.localPosition.dx, width),
                  onHorizontalDragUpdate: (d) =>
                      _updateIndexFromLocalX(d.localPosition.dx, width),
                  child: SizedBox(
                    height: _chartHeight,
                    width: width,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RepaintBoundary(
                          child: CustomPaint(
                            painter: _StaticChartPainter(
                              series: _prepared,
                              tokens: t,
                              padding: _padding,
                            ),
                          ),
                        ),
                        RepaintBoundary(
                          child: CustomPaint(
                            painter: _ScrubberOverlayPainter(
                              activeIndex: widget.activeIndex,
                              series: _prepared,
                              tokens: t,
                              padding: _padding,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            color: t.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _PreparedSeries {
  _PreparedSeries({
    required this.stream,
    required this.count,
    required this.hasHr,
    required this.minPace,
    required this.maxPace,
    required this.minHr,
    required this.maxHr,
    required this.minAlt,
    required this.maxAlt,
    required this.cumulativeKm,
    this.targetPaceMinSec,
    this.targetPaceMaxSec,
    this.driftIndex,
  });

  final ActivityStream stream;
  final int count;
  final bool hasHr;
  final double minPace;
  final double maxPace;
  final double minHr;
  final double maxHr;
  final double minAlt;
  final double maxAlt;
  final List<double> cumulativeKm;
  final int? targetPaceMinSec;
  final int? targetPaceMaxSec;
  final int? driftIndex;

  double cumulativeKmAt(int idx) {
    if (cumulativeKm.isEmpty) return 0;
    return cumulativeKm[idx.clamp(0, cumulativeKm.length - 1)];
  }

  static _PreparedSeries fromStream(
    ActivityStream stream, {
    int? targetPaceMinSec,
    int? targetPaceMaxSec,
    DriftAnnotation? driftAnnotation,
  }) {
    final count = [
      stream.timeSec.length,
      stream.paceSec.length,
    ].reduce(math.min);

    if (count < 2) {
      return _PreparedSeries(
        stream: stream,
        count: count,
        hasHr: false,
        minPace: 200,
        maxPace: 500,
        minHr: 100,
        maxHr: 190,
        minAlt: 0,
        maxAlt: 10,
        cumulativeKm: const [],
      );
    }

    var pMin = double.infinity;
    var pMax = double.negativeInfinity;
    var hrMin = double.infinity;
    var hrMax = double.negativeInfinity;
    var aMin = double.infinity;
    var aMax = double.negativeInfinity;
    var hasHr = false;

    final cumKm = List<double>.filled(count, 0);
    for (var i = 0; i < count; i++) {
      final p = stream.paceSec[i];
      if (p != null && p > 90 && p < 900) {
        if (p < pMin) pMin = p;
        if (p > pMax) pMax = p;
      }
      if (i > 0) {
        final dt = math.max(0, stream.timeSec[i] - stream.timeSec[i - 1]);
        final paceForStep = (p != null && p > 90 && p < 900) ? p : 360.0;
        cumKm[i] = cumKm[i - 1] + (dt / paceForStep);
      }

      if (i < stream.hr.length) {
        final h = stream.hr[i];
        if (h != null && h > 40 && h < 240) {
          hasHr = true;
          if (h < hrMin) hrMin = h;
          if (h > hrMax) hrMax = h;
        }
      }

      if (i < stream.altM.length) {
        final a = stream.altM[i];
        if (a != null && a.isFinite) {
          if (a < aMin) aMin = a;
          if (a > aMax) aMax = a;
        }
      }
    }

    if (targetPaceMinSec != null) {
      pMin = math.min(pMin, targetPaceMinSec.toDouble());
      pMax = math.max(pMax, targetPaceMinSec.toDouble());
    }
    if (targetPaceMaxSec != null) {
      pMin = math.min(pMin, targetPaceMaxSec.toDouble());
      pMax = math.max(pMax, targetPaceMaxSec.toDouble());
    }

    if (!pMin.isFinite || !pMax.isFinite) {
      pMin = 240;
      pMax = 420;
    } else if ((pMax - pMin).abs() < 15) {
      pMin -= 10;
      pMax += 10;
    }

    if (!hasHr || !hrMin.isFinite || !hrMax.isFinite) {
      hrMin = 100;
      hrMax = 180;
    } else if ((hrMax - hrMin).abs() < 10) {
      hrMin -= 5;
      hrMax += 5;
    }

    if (!aMin.isFinite || !aMax.isFinite) {
      aMin = 0;
      aMax = 10;
    } else if ((aMax - aMin).abs() < 2) {
      aMax = aMin + 5;
    }

    int? driftIdx;
    if (driftAnnotation?.detected == true) {
      final kmMark = driftAnnotation?.kmMark?.toDouble();
      if (kmMark != null && kmMark > 0) {
        for (var i = 0; i < count; i++) {
          if (cumKm[i] >= kmMark) {
            driftIdx = i;
            break;
          }
        }
      }
      driftIdx ??= (count * 0.55).round().clamp(0, count - 1);
    }

    return _PreparedSeries(
      stream: stream,
      count: count,
      hasHr: hasHr,
      minPace: pMin - 6,
      maxPace: pMax + 6,
      minHr: hrMin - 4,
      maxHr: hrMax + 4,
      minAlt: aMin,
      maxAlt: aMax,
      cumulativeKm: cumKm,
      targetPaceMinSec: targetPaceMinSec,
      targetPaceMaxSec: targetPaceMaxSec,
      driftIndex: driftIdx,
    );
  }

  double xForIndex(int idx, Rect plotRect) {
    if (count <= 1) return plotRect.left;
    return plotRect.left + (idx / (count - 1)) * plotRect.width;
  }

  double? yForPace(double? pace, Rect plotRect) {
    if (pace == null || pace <= 90 || pace >= 900) return null;
    final norm = ((pace - minPace) / (maxPace - minPace)).clamp(0.0, 1.0);
    return plotRect.top + norm * plotRect.height;
  }

  double? yForHr(double? hr, Rect plotRect) {
    if (hr == null || hr <= 40 || hr >= 240) return null;
    final norm = ((hr - minHr) / (maxHr - minHr)).clamp(0.0, 1.0);
    return plotRect.bottom - norm * plotRect.height;
  }

  double yForAlt(double alt, Rect plotRect) {
    final norm = ((alt - minAlt) / (maxAlt - minAlt)).clamp(0.0, 1.0);
    return plotRect.bottom - norm * (plotRect.height * 0.45);
  }
}

class _StaticChartPainter extends CustomPainter {
  const _StaticChartPainter({
    required this.series,
    required this.tokens,
    required this.padding,
  });

  final _PreparedSeries series;
  final AppColorTokens tokens;
  final EdgeInsets padding;

  @override
  void paint(Canvas canvas, Size size) {
    final plotRect = Rect.fromLTWH(
      padding.left,
      padding.top,
      math.max(1, size.width - padding.left - padding.right),
      math.max(1, size.height - padding.top - padding.bottom),
    );

    final gridPaint = Paint()
      ..color = tokens.line.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = plotRect.top + (plotRect.height / 3) * i;
      canvas.drawLine(
        Offset(plotRect.left, y),
        Offset(plotRect.right, y),
        gridPaint,
      );
    }

    if (series.stream.altM.isNotEmpty) {
      final altPath = Path();
      var started = false;
      var lastX = plotRect.left;
      for (var i = 0; i < series.count && i < series.stream.altM.length; i++) {
        final alt = series.stream.altM[i];
        if (alt == null || !alt.isFinite) continue;
        final x = series.xForIndex(i, plotRect);
        final y = series.yForAlt(alt, plotRect);
        if (!started) {
          altPath.moveTo(x, plotRect.bottom);
          altPath.lineTo(x, y);
          started = true;
        } else {
          altPath.lineTo(x, y);
        }
        lastX = x;
      }
      if (started) {
        altPath.lineTo(lastX, plotRect.bottom);
        altPath.close();
        canvas.drawPath(
          altPath,
          Paint()..color = tokens.elev.withValues(alpha: 0.22),
        );
      }
    }

    if (series.targetPaceMinSec != null) {
      final targetSec = series.targetPaceMaxSec != null
          ? (series.targetPaceMinSec! + series.targetPaceMaxSec!) / 2.0
          : series.targetPaceMinSec!.toDouble();
      final y = series.yForPace(targetSec, plotRect);
      if (y != null) {
        _drawDashedLine(
          canvas,
          Offset(plotRect.left, y),
          Offset(plotRect.right, y),
          Paint()
            ..color = tokens.accent.withValues(alpha: 0.75)
            ..strokeWidth = 1.4,
        );
      }
    }

    _drawPolyline(
      canvas,
      plotRect,
      tokens.pace,
      2.1,
      (i) => series.yForPace(series.stream.paceSec[i], plotRect),
    );

    if (series.hasHr) {
      _drawPolyline(
        canvas,
        plotRect,
        tokens.hr,
        1.7,
        (i) => i < series.stream.hr.length
            ? series.yForHr(series.stream.hr[i], plotRect)
            : null,
      );
    }

    if (series.driftIndex != null) {
      final x = series.xForIndex(series.driftIndex!, plotRect);
      _drawDashedLine(
        canvas,
        Offset(x, plotRect.top),
        Offset(x, plotRect.bottom),
        Paint()
          ..color = tokens.z4.withValues(alpha: 0.85)
          ..strokeWidth = 1.4,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: 'Drift',
          style: TextStyle(
            color: tokens.z4,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final pillX = (x - tp.width / 2 - 5)
          .clamp(plotRect.left, plotRect.right - tp.width - 10);
      final pillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(pillX, plotRect.top + 2, tp.width + 10, tp.height + 4),
        const Radius.circular(6),
      );
      canvas.drawRRect(
        pillRect,
        Paint()..color = tokens.surface.withValues(alpha: 0.92),
      );
      tp.paint(canvas, Offset(pillX + 5, plotRect.top + 4));
    }

    final startLabel = TextPainter(
      text: TextSpan(
        text: '0:00',
        style: TextStyle(color: tokens.muted, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    startLabel.paint(canvas, Offset(plotRect.left, plotRect.bottom + 5));

    final endTime = series.stream.timeSec.last;
    final endLabel = TextPainter(
      text: TextSpan(
        text: formatDurationClock(endTime),
        style: TextStyle(color: tokens.muted, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    endLabel.paint(
      canvas,
      Offset(plotRect.right - endLabel.width, plotRect.bottom + 5),
    );
  }

  void _drawPolyline(
    Canvas canvas,
    Rect plotRect,
    Color color,
    double strokeWidth,
    double? Function(int index) ySelector,
  ) {
    final path = Path();
    var penDown = false;
    for (var i = 0; i < series.count; i++) {
      final y = ySelector(i);
      if (y == null) {
        penDown = false;
        continue;
      }
      final x = series.xForIndex(i, plotRect);
      if (!penDown) {
        path.moveTo(x, y);
        penDown = true;
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
    const dash = 5.0;
    const gap = 4.0;
    final total = (p2 - p1).distance;
    if (total <= 0) return;
    final dir = (p2 - p1) / total;
    var current = 0.0;
    while (current < total) {
      final next = math.min(current + dash, total);
      canvas.drawLine(p1 + dir * current, p1 + dir * next, paint);
      current += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _StaticChartPainter oldDelegate) {
    return oldDelegate.series != series || oldDelegate.tokens != tokens;
  }
}

class _ScrubberOverlayPainter extends CustomPainter {
  _ScrubberOverlayPainter({
    required this.activeIndex,
    required this.series,
    required this.tokens,
    required this.padding,
  }) : super(repaint: activeIndex);

  final ValueNotifier<int?> activeIndex;
  final _PreparedSeries series;
  final AppColorTokens tokens;
  final EdgeInsets padding;

  @override
  void paint(Canvas canvas, Size size) {
    final idx = activeIndex.value;
    if (idx == null || idx < 0 || idx >= series.count) return;

    final plotRect = Rect.fromLTWH(
      padding.left,
      padding.top,
      math.max(1, size.width - padding.left - padding.right),
      math.max(1, size.height - padding.top - padding.bottom),
    );

    final x = series.xForIndex(idx, plotRect);
    canvas.drawLine(
      Offset(x, plotRect.top),
      Offset(x, plotRect.bottom),
      Paint()
        ..color = tokens.text.withValues(alpha: 0.75)
        ..strokeWidth = 1.3,
    );

    final paceVal = series.stream.paceSec[idx];
    final paceY = series.yForPace(paceVal, plotRect);
    if (paceY != null) {
      canvas.drawCircle(Offset(x, paceY), 4.5, Paint()..color = tokens.pace);
      canvas.drawCircle(
        Offset(x, paceY),
        4.5,
        Paint()
          ..color = tokens.surface
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    final hrVal = idx < series.stream.hr.length ? series.stream.hr[idx] : null;
    final hrY = series.yForHr(hrVal, plotRect);
    if (hrY != null) {
      canvas.drawCircle(Offset(x, hrY), 4.5, Paint()..color = tokens.hr);
      canvas.drawCircle(
        Offset(x, hrY),
        4.5,
        Paint()
          ..color = tokens.surface
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    final timeSec = series.stream.timeSec[idx];
    final altVal =
        idx < series.stream.altM.length ? series.stream.altM[idx] : null;
    final kmText = series.cumulativeKmAt(idx).toStringAsFixed(2);
    final lines = <String>[
      '${formatDurationClock(timeSec)} · $kmText km',
      'Pace ${formatPace(paceVal)}',
      if (hrVal != null && hrVal > 0) 'HR ${hrVal.round()} bpm',
      if (altVal != null && altVal.isFinite) 'Elev ${altVal.round()} m',
    ];

    final tp = TextPainter(
      text: TextSpan(
        text: lines.join('\n'),
        style: TextStyle(
          color: tokens.text,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          height: 1.3,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    const boxPad = 8.0;
    final boxW = tp.width + boxPad * 2;
    final boxH = tp.height + boxPad * 2;
    final preferRight = x + 10 + boxW <= plotRect.right;
    final boxX = preferRight
        ? x + 10
        : math.max(plotRect.left, x - 10 - boxW);
    final boxY = plotRect.top + 4;

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(boxX, boxY, boxW, boxH),
      const Radius.circular(10),
    );
    canvas.drawRRect(
      rrect,
      Paint()..color = tokens.surface2.withValues(alpha: 0.96),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = tokens.line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    tp.paint(canvas, Offset(boxX + boxPad, boxY + boxPad));
  }

  @override
  bool shouldRepaint(covariant _ScrubberOverlayPainter oldDelegate) {
    return oldDelegate.series != series || oldDelegate.tokens != tokens;
  }
}

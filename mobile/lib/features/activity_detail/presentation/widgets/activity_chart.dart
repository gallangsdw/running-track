import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../home/domain/home_models.dart';
import '../../domain/activity_detail_models.dart';

class ActivityInteractiveChart extends StatefulWidget {
  const ActivityInteractiveChart({
    required this.stream,
    required this.activeIndex,
    this.avgPaceSec,
    this.avgHr,
    this.maxHr,
    this.elevGainM,
    this.hrDriftPct,
    this.targetPaceMinSec,
    this.targetPaceMaxSec,
    this.driftAnnotation,
    super.key,
  });

  final ActivityStream stream;
  final ValueNotifier<int?> activeIndex;
  final int? avgPaceSec;
  final int? avgHr;
  final int? maxHr;
  final int? elevGainM;
  final double? hrDriftPct;
  final int? targetPaceMinSec;
  final int? targetPaceMaxSec;
  final DriftAnnotation? driftAnnotation;

  @override
  State<ActivityInteractiveChart> createState() =>
      _ActivityInteractiveChartState();
}

class _ActivityInteractiveChartState extends State<ActivityInteractiveChart> {
  static const double _panelHeight = 156;
  static const EdgeInsets _padding = EdgeInsets.fromLTRB(44, 12, 8, 22);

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

    final targetPaceAvg = widget.targetPaceMinSec != null
        ? (widget.targetPaceMaxSec != null
            ? ((widget.targetPaceMinSec! + widget.targetPaceMaxSec!) / 2).round()
            : widget.targetPaceMinSec!)
        : null;
    final paceSummary = [
      if (widget.avgPaceSec != null) 'rata ${formatPace(widget.avgPaceSec)}',
      if (targetPaceAvg != null)
        'target ${formatPace(targetPaceAvg, includeUnit: false)}',
    ].join(' · ');

    final hrSummary = [
      if (widget.avgHr != null) 'rata ${widget.avgHr}',
      if (widget.maxHr != null) 'maks ${widget.maxHr} bpm',
    ].join(' · ');

    final elevSummary =
        'naik ${formatElevation(widget.elevGainM ?? _prepared.computedElevGain)}';

    final driftLabel = widget.hrDriftPct != null
        ? 'drift ${widget.hrDriftPct! >= 0 ? '+' : ''}${widget.hrDriftPct!.toStringAsFixed(0)}%'
        : 'drift';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ChartPanelCard(
          title: 'PACE',
          titleColor: t.pace,
          summary: paceSummary,
          legends: [
            (color: t.pace, label: 'Pace'),
            if (targetPaceAvg != null) (color: t.muted, label: 'Target'),
            (color: t.elev, label: 'Elevasi'),
          ],
          height: _panelHeight,
          onScrub: _updateIndexFromLocalX,
          onClear: () {
            widget.activeIndex.value = null;
            _lastHapticBoundary = null;
          },
          staticPainter: _StaticPanelPainter(
            kind: _PanelKind.pace,
            series: _prepared,
            tokens: t,
            padding: _padding,
          ),
          overlayPainter: _PanelScrubberOverlayPainter(
            kind: _PanelKind.pace,
            activeIndex: widget.activeIndex,
            series: _prepared,
            tokens: t,
            padding: _padding,
          ),
        ),
        if (_prepared.hasHr) ...[
          const SizedBox(height: 14),
          _ChartPanelCard(
            title: 'DETAK JANTUNG',
            titleColor: t.hr,
            summary: hrSummary,
            legends: [
              (color: t.hr, label: 'HR'),
              if (_prepared.driftIndex != null)
                (color: t.fatigue, label: 'Drift'),
              (color: t.elev, label: 'Elevasi'),
            ],
            height: _panelHeight,
            onScrub: _updateIndexFromLocalX,
            onClear: () {
              widget.activeIndex.value = null;
              _lastHapticBoundary = null;
            },
            staticPainter: _StaticPanelPainter(
              kind: _PanelKind.hr,
              series: _prepared,
              tokens: t,
              padding: _padding,
              driftLabel: driftLabel,
            ),
            overlayPainter: _PanelScrubberOverlayPainter(
              kind: _PanelKind.hr,
              activeIndex: widget.activeIndex,
              series: _prepared,
              tokens: t,
              padding: _padding,
            ),
          ),
        ],
        const SizedBox(height: 14),
        _ChartPanelCard(
          title: 'ELEVASI',
          titleColor: t.elev,
          summary: elevSummary,
          legends: [
            (color: t.elev, label: 'Elevasi (m)'),
          ],
          height: _panelHeight,
          onScrub: _updateIndexFromLocalX,
          onClear: () {
            widget.activeIndex.value = null;
            _lastHapticBoundary = null;
          },
          staticPainter: _StaticPanelPainter(
            kind: _PanelKind.elev,
            series: _prepared,
            tokens: t,
            padding: _padding,
          ),
          overlayPainter: _PanelScrubberOverlayPainter(
            kind: _PanelKind.elev,
            activeIndex: widget.activeIndex,
            series: _prepared,
            tokens: t,
            padding: _padding,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          widget.driftAnnotation?.detected == true &&
                  widget.driftAnnotation?.note != null
              ? '▲ Anotasi drift: ${widget.driftAnnotation!.note} · Geser grafik untuk melihat angka presisi, peta rute & haptic'
              : 'Geser jari pada grafik mana pun untuk menggerakkan scrubber, peta rute & haptic (ketuk ganda untuk sembunyikan)',
          style: TextStyle(color: t.muted, fontSize: 11, height: 1.4),
        ),
      ],
    );
  }
}

class _ChartPanelCard extends StatelessWidget {
  const _ChartPanelCard({
    required this.title,
    required this.titleColor,
    required this.summary,
    required this.legends,
    required this.height,
    required this.onScrub,
    required this.onClear,
    required this.staticPainter,
    required this.overlayPainter,
  });

  final String title;
  final Color titleColor;
  final String summary;
  final List<({Color color, String label})> legends;
  final double height;
  final void Function(double dx, double width) onScrub;
  final VoidCallback onClear;
  final CustomPainter staticPainter;
  final CustomPainter overlayPainter;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    summary,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.tabularNums(
                      TextStyle(
                        color: t.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: legends
                  .map(
                    (item) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: item.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          item.label,
                          style: TextStyle(
                            color: t.muted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 6),
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => onScrub(d.localPosition.dx, width),
                  onDoubleTap: onClear,
                  onHorizontalDragStart: (d) =>
                      onScrub(d.localPosition.dx, width),
                  onHorizontalDragUpdate: (d) =>
                      onScrub(d.localPosition.dx, width),
                  child: SizedBox(
                    height: height,
                    width: width,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RepaintBoundary(
                          child: CustomPaint(painter: staticPainter),
                        ),
                        RepaintBoundary(
                          child: CustomPaint(painter: overlayPainter),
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

enum _PanelKind { pace, hr, elev }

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
    required this.computedElevGain,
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
  final int computedElevGain;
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
        computedElevGain: 0,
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
    var elevGain = 0.0;
    double? prevAlt;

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
          if (prevAlt != null && a > prevAlt) {
            elevGain += a - prevAlt;
          }
          prevAlt = a;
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
      computedElevGain: elevGain.round(),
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

  double yForAlt(double alt, Rect plotRect, {double heightScale = 1.0}) {
    final norm = ((alt - minAlt) / (maxAlt - minAlt)).clamp(0.0, 1.0);
    return plotRect.bottom - norm * (plotRect.height * heightScale);
  }
}

class _StaticPanelPainter extends CustomPainter {
  const _StaticPanelPainter({
    required this.kind,
    required this.series,
    required this.tokens,
    required this.padding,
    this.driftLabel = 'drift',
  });

  final _PanelKind kind;
  final _PreparedSeries series;
  final AppColorTokens tokens;
  final EdgeInsets padding;
  final String driftLabel;

  @override
  void paint(Canvas canvas, Size size) {
    final plotRect = Rect.fromLTWH(
      padding.left,
      padding.top,
      math.max(1, size.width - padding.left - padding.right),
      math.max(1, size.height - padding.top - padding.bottom),
    );

    final gridPaint = Paint()
      ..color = tokens.line.withValues(alpha: 0.65)
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = plotRect.top + (plotRect.height / 2) * i;
      canvas.drawLine(
        Offset(plotRect.left, y),
        Offset(plotRect.right, y),
        gridPaint,
      );
    }

    _drawYAxisLabels(canvas, plotRect);
    _drawXAxisLabels(canvas, plotRect);

    _drawElevationBackdrop(
      canvas,
      plotRect,
      isPrimary: kind == _PanelKind.elev,
    );

    if (kind == _PanelKind.pace) {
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
              ..color = tokens.muted.withValues(alpha: 0.75)
              ..strokeWidth = 1.2,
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
    } else if (kind == _PanelKind.hr) {
      _drawPolyline(
        canvas,
        plotRect,
        tokens.hr,
        1.9,
        (i) => i < series.stream.hr.length
            ? series.yForHr(series.stream.hr[i], plotRect)
            : null,
      );

      if (series.driftIndex != null) {
        final x = series.xForIndex(series.driftIndex!, plotRect);
        _drawDashedLine(
          canvas,
          Offset(x, plotRect.top),
          Offset(x, plotRect.bottom),
          Paint()
            ..color = tokens.fatigue.withValues(alpha: 0.9)
            ..strokeWidth = 1.4,
        );

        final tp = TextPainter(
          text: TextSpan(
            text: driftLabel,
            style: TextStyle(
              color: tokens.fatigue,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final labelX = (x + 5)
            .clamp(
              plotRect.left,
              math.max(plotRect.left, plotRect.right - tp.width),
            )
            .toDouble();
        tp.paint(canvas, Offset(labelX, plotRect.bottom - tp.height - 2));
      }
    }
  }

  void _drawYAxisLabels(Canvas canvas, Rect plotRect) {
    final labels = switch (kind) {
      _PanelKind.pace => [
          formatPace(series.minPace, includeUnit: false),
          formatPace((series.minPace + series.maxPace) / 2, includeUnit: false),
          formatPace(series.maxPace, includeUnit: false),
        ],
      _PanelKind.hr => [
          '${series.maxHr.round()}',
          '${((series.minHr + series.maxHr) / 2).round()}',
          '${series.minHr.round()}',
        ],
      _PanelKind.elev => [
          '${series.maxAlt.round()}m',
          '${((series.minAlt + series.maxAlt) / 2).round()}m',
          '${series.minAlt.round()}m',
        ],
    };

    for (var i = 0; i < 3; i++) {
      final y = plotRect.top + (plotRect.height / 2) * i;
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(
            color: tokens.muted,
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = math.max(0.0, plotRect.left - tp.width - 6);
      final dy = (y - tp.height / 2).clamp(0.0, plotRect.bottom - tp.height / 2);
      tp.paint(canvas, Offset(x, dy.toDouble()));
    }
  }

  void _drawXAxisLabels(Canvas canvas, Rect plotRect) {
    final totalKm = series.cumulativeKm.isNotEmpty ? series.cumulativeKm.last : 0.0;
    final totalSec = series.stream.timeSec.isNotEmpty ? series.stream.timeSec.last : 0;

    final useKm = totalKm >= 0.4;
    final texts = useKm
        ? [
            '0 km',
            '${(totalKm / 2).toStringAsFixed(1)} km',
            '${totalKm.toStringAsFixed(1)} km',
          ]
        : [
            '0:00',
            formatDurationClock(totalSec / 2),
            formatDurationClock(totalSec),
          ];

    for (var i = 0; i < 3; i++) {
      final tp = TextPainter(
        text: TextSpan(
          text: texts[i],
          style: TextStyle(
            color: tokens.muted,
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final double x;
      if (i == 0) {
        x = plotRect.left;
      } else if (i == 1) {
        x = plotRect.left + (plotRect.width - tp.width) / 2;
      } else {
        x = plotRect.right - tp.width;
      }
      tp.paint(canvas, Offset(x, plotRect.bottom + 5));
    }
  }

  void _drawElevationBackdrop(
    Canvas canvas,
    Rect plotRect, {
    required bool isPrimary,
  }) {
    if (series.stream.altM.isEmpty) return;
    final fillPath = Path();
    final strokePath = Path();
    var started = false;
    var lastX = plotRect.left;
    final scale = isPrimary ? 0.88 : 0.65;

    for (var i = 0; i < series.count && i < series.stream.altM.length; i++) {
      final alt = series.stream.altM[i];
      if (alt == null || !alt.isFinite) continue;
      final x = series.xForIndex(i, plotRect);
      final y = series.yForAlt(alt, plotRect, heightScale: scale);
      if (!started) {
        fillPath.moveTo(x, plotRect.bottom);
        fillPath.lineTo(x, y);
        strokePath.moveTo(x, y);
        started = true;
      } else {
        fillPath.lineTo(x, y);
        strokePath.lineTo(x, y);
      }
      lastX = x;
    }

    if (!started) return;
    fillPath.lineTo(lastX, plotRect.bottom);
    fillPath.close();

    canvas.drawPath(
      fillPath,
      Paint()..color = tokens.elev.withValues(alpha: isPrimary ? 0.25 : 0.14),
    );
    canvas.drawPath(
      strokePath,
      Paint()
        ..color = tokens.elev.withValues(alpha: isPrimary ? 0.95 : 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isPrimary ? 1.8 : 1.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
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
    const dash = 4.5;
    const gap = 3.5;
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
  bool shouldRepaint(covariant _StaticPanelPainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.series != series ||
        oldDelegate.tokens != tokens ||
        oldDelegate.driftLabel != driftLabel;
  }
}

class _PanelScrubberOverlayPainter extends CustomPainter {
  _PanelScrubberOverlayPainter({
    required this.kind,
    required this.activeIndex,
    required this.series,
    required this.tokens,
    required this.padding,
  }) : super(repaint: activeIndex);

  final _PanelKind kind;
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
        ..strokeWidth = 1.2,
    );

    double? dotY;
    Color dotColor;
    String valueLabel;

    final timeSec = series.stream.timeSec[idx];
    final kmText = series.cumulativeKmAt(idx).toStringAsFixed(2);

    switch (kind) {
      case _PanelKind.pace:
        final p = series.stream.paceSec[idx];
        dotY = series.yForPace(p, plotRect);
        dotColor = tokens.pace;
        valueLabel =
            '${formatDurationClock(timeSec)} · $kmText km · ${formatPace(p)}';
      case _PanelKind.hr:
        final h = idx < series.stream.hr.length ? series.stream.hr[idx] : null;
        dotY = series.yForHr(h, plotRect);
        dotColor = tokens.hr;
        valueLabel = h != null && h > 0
            ? '${formatDurationClock(timeSec)} · ${h.round()} bpm'
            : formatDurationClock(timeSec);
      case _PanelKind.elev:
        final a =
            idx < series.stream.altM.length ? series.stream.altM[idx] : null;
        dotY = (a != null && a.isFinite)
            ? series.yForAlt(a, plotRect, heightScale: 0.88)
            : null;
        dotColor = tokens.elev;
        valueLabel = (a != null && a.isFinite)
            ? '${formatDurationClock(timeSec)} · ${a.round()} m'
            : formatDurationClock(timeSec);
    }

    if (dotY != null) {
      canvas.drawCircle(Offset(x, dotY), 4, Paint()..color = dotColor);
      canvas.drawCircle(
        Offset(x, dotY),
        4,
        Paint()
          ..color = tokens.surface
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    final tp = TextPainter(
      text: TextSpan(
        text: valueLabel,
        style: TextStyle(
          color: tokens.text,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    const padX = 7.0;
    const padY = 4.0;
    final boxW = tp.width + padX * 2;
    final boxH = tp.height + padY * 2;
    final preferRight = x + 8 + boxW <= plotRect.right;
    final boxX = preferRight
        ? x + 8
        : math.max(plotRect.left, x - 8 - boxW).toDouble();
    final boxY = plotRect.top + 2;

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(boxX, boxY, boxW, boxH),
      const Radius.circular(8),
    );
    canvas.drawRRect(
      rrect,
      Paint()..color = tokens.surface2.withValues(alpha: 0.95),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = tokens.line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    tp.paint(canvas, Offset(boxX + padX, boxY + padY));
  }

  @override
  bool shouldRepaint(covariant _PanelScrubberOverlayPainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.series != series ||
        oldDelegate.tokens != tokens;
  }
}

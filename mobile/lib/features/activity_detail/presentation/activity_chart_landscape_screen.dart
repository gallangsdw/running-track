import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../home/domain/home_models.dart';
import '../domain/activity_detail_models.dart';
import 'widgets/chart_series.dart';

class ActivityChartLandscapeScreen extends StatefulWidget {
  const ActivityChartLandscapeScreen({
    required this.stream,
    this.title,
    this.avgPaceSec,
    this.avgHr,
    this.maxHr,
    this.hrDriftPct,
    this.targetPaceMinSec,
    this.targetPaceMaxSec,
    this.driftAnnotation,
    super.key,
  });

  final ActivityStream stream;
  final String? title;
  final int? avgPaceSec;
  final int? avgHr;
  final int? maxHr;
  final double? hrDriftPct;
  final int? targetPaceMinSec;
  final int? targetPaceMaxSec;
  final DriftAnnotation? driftAnnotation;

  @override
  State<ActivityChartLandscapeScreen> createState() =>
      _ActivityChartLandscapeScreenState();
}

class _ActivityChartLandscapeScreenState
    extends State<ActivityChartLandscapeScreen> {
  final ValueNotifier<int?> _activeIndex = ValueNotifier<int?>(null);

  late ChartSeriesData _series;
  bool _combined = true;
  int? _lastHapticBoundary;

  @override
  void initState() {
    super.initState();
    _series = ChartSeriesData.fromStream(
      widget.stream,
      adaptiveBucket: false,
      targetPaceMinSec: widget.targetPaceMinSec,
      targetPaceMaxSec: widget.targetPaceMaxSec,
      driftAnnotation: widget.driftAnnotation,
    );
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void didUpdateWidget(covariant ActivityChartLandscapeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stream != widget.stream ||
        oldWidget.targetPaceMinSec != widget.targetPaceMinSec ||
        oldWidget.targetPaceMaxSec != widget.targetPaceMaxSec ||
        oldWidget.driftAnnotation != widget.driftAnnotation) {
      _series = ChartSeriesData.fromStream(
        widget.stream,
        adaptiveBucket: false,
        targetPaceMinSec: widget.targetPaceMinSec,
        targetPaceMaxSec: widget.targetPaceMaxSec,
        driftAnnotation: widget.driftAnnotation,
      );
      _lastHapticBoundary = null;
    }
  }

  @override
  void dispose() {
    _activeIndex.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
    ]);
    super.dispose();
  }

  EdgeInsets get _combinedPadding =>
      EdgeInsets.fromLTRB(48, 12, _series.hasHr ? 42 : 16, 24);

  static const EdgeInsets _splitTopPadding = EdgeInsets.fromLTRB(48, 22, 16, 8);
  static const EdgeInsets _splitBottomPadding =
      EdgeInsets.fromLTRB(48, 22, 16, 24);

  void _updateScrub(double dx, double width, EdgeInsets padding) {
    final count = _series.count;
    if (count < 2) return;
    final plotLeft = padding.left;
    final plotWidth = math.max(1.0, width - padding.left - padding.right);
    final t = ((dx - plotLeft) / plotWidth).clamp(0.0, 1.0);
    final idx = (t * (count - 1)).round().clamp(0, count - 1);

    if (_activeIndex.value != idx) {
      _activeIndex.value = idx;
      _maybeTriggerBoundaryHaptic(idx);
    }
  }

  void _maybeTriggerBoundaryHaptic(int idx) {
    final kmBucket = _series.cumulativeKmAt(idx).floor();
    final nearDrift =
        _series.driftIndex != null && (idx - _series.driftIndex!).abs() <= 2;
    final boundaryKey = nearDrift ? -1000 : kmBucket;

    if (_lastHapticBoundary != null && _lastHapticBoundary != boundaryKey) {
      if (kmBucket > 0 || nearDrift) {
        HapticFeedback.selectionClick();
      }
    }
    _lastHapticBoundary = boundaryKey;
  }

  void _clearScrub() {
    _activeIndex.value = null;
    _lastHapticBoundary = null;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final driftLabel = widget.hrDriftPct != null
        ? 'drift ${widget.hrDriftPct! >= 0 ? '+' : ''}${widget.hrDriftPct!.toStringAsFixed(0)}%'
        : 'drift';

    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            children: [
              _buildHudBar(context, t),
              const SizedBox(height: 6),
              Expanded(
                child: _series.count < 2
                    ? Center(
                        child: Text(
                          'Data grafik stream tidak tersedia.',
                          style: TextStyle(color: t.muted, fontSize: 13),
                        ),
                      )
                    : (_combined || !_series.hasHr)
                        ? _buildCombinedPanel(t, driftLabel)
                        : _buildSplitPanels(t, driftLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHudBar(BuildContext context, AppColorTokens t) {
    final idleSummaryParts = <String>[
      if (widget.avgPaceSec != null) 'Pace rata ${formatPace(widget.avgPaceSec)}',
      if (widget.avgHr != null) 'HR rata ${widget.avgHr}',
      if (widget.maxHr != null) 'maks ${widget.maxHr} bpm',
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: t.line),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Tutup',
            visualDensity: VisualDensity.compact,
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(Icons.close_rounded, color: t.text, size: 20),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: ValueListenableBuilder<int?>(
              valueListenable: _activeIndex,
              builder: (context, idx, _) {
                if (idx != null && idx >= 0 && idx < _series.count) {
                  final timeSec = _series.timeSec[idx];
                  final kmText = _series.cumulativeKmAt(idx).toStringAsFixed(2);
                  final pace = _series.paceSec[idx];
                  final hr = idx < _series.hr.length ? _series.hr[idx] : null;
                  final alt =
                      idx < _series.altM.length ? _series.altM[idx] : null;

                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Text(
                          '${formatDurationClock(timeSec)} · $kmText km',
                          style: AppTheme.tabularNums(
                            TextStyle(
                              color: t.text,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        _HudMetricChip(
                          color: t.pace,
                          label: 'Pace ${formatPace(pace)}',
                        ),
                        if (hr != null && hr > 0) ...[
                          const SizedBox(width: 10),
                          _HudMetricChip(
                            color: t.hr,
                            label: 'HR ${hr.round()} bpm',
                          ),
                        ],
                        if (alt != null && alt.isFinite) ...[
                          const SizedBox(width: 10),
                          _HudMetricChip(
                            color: t.elev,
                            label: 'Elev ${alt.round()} m',
                          ),
                        ],
                      ],
                    ),
                  );
                }

                return Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.title ?? 'Detail Grafik Pace & HR',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: t.text,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (idleSummaryParts.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          idleSummaryParts.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.tabularNums(
                            TextStyle(
                              color: t.muted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
          if (_series.hasHr) ...[
            const SizedBox(width: 8),
            _ModeTogglePill(
              combined: _combined,
              onChanged: (value) {
                if (_combined != value) {
                  setState(() => _combined = value);
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCombinedPanel(AppColorTokens t, String driftLabel) {
    final padding = _combinedPadding;
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.line),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _updateScrub(d.localPosition.dx, width, padding),
            onDoubleTap: _clearScrub,
            onHorizontalDragStart: (d) =>
                _updateScrub(d.localPosition.dx, width, padding),
            onHorizontalDragUpdate: (d) =>
                _updateScrub(d.localPosition.dx, width, padding),
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(
                    painter: _LandscapeStaticPainter(
                      mode: _LandscapePanelMode.combined,
                      series: _series,
                      tokens: t,
                      padding: padding,
                      driftLabel: driftLabel,
                      showXAxis: true,
                    ),
                  ),
                ),
                RepaintBoundary(
                  child: CustomPaint(
                    painter: _LandscapeOverlayPainter(
                      mode: _LandscapePanelMode.combined,
                      activeIndex: _activeIndex,
                      series: _series,
                      tokens: t,
                      padding: padding,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSplitPanels(AppColorTokens t, String driftLabel) {
    return Column(
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: t.line),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) =>
                      _updateScrub(d.localPosition.dx, width, _splitTopPadding),
                  onDoubleTap: _clearScrub,
                  onHorizontalDragStart: (d) =>
                      _updateScrub(d.localPosition.dx, width, _splitTopPadding),
                  onHorizontalDragUpdate: (d) =>
                      _updateScrub(d.localPosition.dx, width, _splitTopPadding),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: _LandscapeStaticPainter(
                            mode: _LandscapePanelMode.paceOnly,
                            series: _series,
                            tokens: t,
                            padding: _splitTopPadding,
                            driftLabel: driftLabel,
                            showXAxis: false,
                          ),
                        ),
                      ),
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: _LandscapeOverlayPainter(
                            mode: _LandscapePanelMode.paceOnly,
                            activeIndex: _activeIndex,
                            series: _series,
                            tokens: t,
                            padding: _splitTopPadding,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: t.line),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _updateScrub(
                    d.localPosition.dx,
                    width,
                    _splitBottomPadding,
                  ),
                  onDoubleTap: _clearScrub,
                  onHorizontalDragStart: (d) => _updateScrub(
                    d.localPosition.dx,
                    width,
                    _splitBottomPadding,
                  ),
                  onHorizontalDragUpdate: (d) => _updateScrub(
                    d.localPosition.dx,
                    width,
                    _splitBottomPadding,
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: _LandscapeStaticPainter(
                            mode: _LandscapePanelMode.hrOnly,
                            series: _series,
                            tokens: t,
                            padding: _splitBottomPadding,
                            driftLabel: driftLabel,
                            showXAxis: true,
                          ),
                        ),
                      ),
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: _LandscapeOverlayPainter(
                            mode: _LandscapePanelMode.hrOnly,
                            activeIndex: _activeIndex,
                            series: _series,
                            tokens: t,
                            padding: _splitBottomPadding,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _HudMetricChip extends StatelessWidget {
  const _HudMetricChip({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: AppTheme.tabularNums(
            TextStyle(
              color: t.text,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _ModeTogglePill extends StatelessWidget {
  const _ModeTogglePill({
    required this.combined,
    required this.onChanged,
  });

  final bool combined;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: t.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ToggleOption(
            label: 'Gabung',
            active: combined,
            onTap: () => onChanged(true),
          ),
          _ToggleOption(
            label: 'Pisah',
            active: !combined,
            onTap: () => onChanged(false),
          ),
        ],
      ),
    );
  }
}

class _ToggleOption extends StatelessWidget {
  const _ToggleOption({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? t.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.black : t.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

enum _LandscapePanelMode { combined, paceOnly, hrOnly }

class _LandscapeStaticPainter extends CustomPainter {
  const _LandscapeStaticPainter({
    required this.mode,
    required this.series,
    required this.tokens,
    required this.padding,
    required this.driftLabel,
    required this.showXAxis,
  });

  final _LandscapePanelMode mode;
  final ChartSeriesData series;
  final AppColorTokens tokens;
  final EdgeInsets padding;
  final String driftLabel;
  final bool showXAxis;

  @override
  void paint(Canvas canvas, Size size) {
    final plotRect = Rect.fromLTWH(
      padding.left,
      padding.top,
      math.max(1, size.width - padding.left - padding.right),
      math.max(1, size.height - padding.top - padding.bottom),
    );

    final gridPaint = Paint()
      ..color = tokens.line.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    const gridSteps = 3;
    for (var i = 0; i <= gridSteps; i++) {
      final y = plotRect.top + (plotRect.height / gridSteps) * i;
      canvas.drawLine(
        Offset(plotRect.left, y),
        Offset(plotRect.right, y),
        gridPaint,
      );
    }

    drawElevationBackdrop(
      canvas,
      plotRect,
      series,
      tokens,
      isPrimary: false,
      fillAlpha: 0.14,
    );

    _drawAxes(canvas, plotRect);
    if (showXAxis) {
      _drawXAxisTicks(canvas, plotRect);
    }

    if (mode != _LandscapePanelMode.hrOnly) {
      if (series.targetPaceMinSec != null) {
        final targetSec = series.targetPaceMaxSec != null
            ? (series.targetPaceMinSec! + series.targetPaceMaxSec!) / 2.0
            : series.targetPaceMinSec!.toDouble();
        final y = series.yForPace(targetSec, plotRect);
        if (y != null) {
          drawChartDashedLine(
            canvas,
            Offset(plotRect.left, y),
            Offset(plotRect.right, y),
            Paint()
              ..color = tokens.muted.withValues(alpha: 0.75)
              ..strokeWidth = 1.2,
          );
        }
      }

      drawSeriesPolyline(
        canvas,
        plotRect,
        series,
        tokens.pace,
        2.0,
        (i) => series.yForPace(series.paceSec[i], plotRect),
        smooth: false,
      );
    }

    if (mode != _LandscapePanelMode.paceOnly && series.hasHr) {
      drawSeriesPolyline(
        canvas,
        plotRect,
        series,
        tokens.hr,
        1.8,
        (i) => i < series.hr.length ? series.yForHr(series.hr[i], plotRect) : null,
        smooth: false,
      );
    }

    if (series.driftIndex != null && mode != _LandscapePanelMode.paceOnly) {
      final x = series.xForIndex(series.driftIndex!, plotRect);
      drawChartDashedLine(
        canvas,
        Offset(x, plotRect.top),
        Offset(x, plotRect.bottom),
        Paint()
          ..color = tokens.fatigue.withValues(alpha: 0.9)
          ..strokeWidth = 1.3,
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

    if (mode != _LandscapePanelMode.combined) {
      final header =
          mode == _LandscapePanelMode.paceOnly ? 'PACE' : 'DETAK JANTUNG';
      final color = mode == _LandscapePanelMode.paceOnly ? tokens.pace : tokens.hr;
      final tp = TextPainter(
        text: TextSpan(
          text: header,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(plotRect.left, 5));
    }
  }

  void _drawAxes(Canvas canvas, Rect plotRect) {
    final drawLeftPace =
        mode == _LandscapePanelMode.combined || mode == _LandscapePanelMode.paceOnly;
    final drawLeftHr = mode == _LandscapePanelMode.hrOnly;
    final drawRightHr = mode == _LandscapePanelMode.combined && series.hasHr;

    if (drawLeftPace || drawLeftHr) {
      final labels = drawLeftPace
          ? [
              formatPace(series.minPace, includeUnit: false),
              formatPace((series.minPace + series.maxPace) / 2, includeUnit: false),
              formatPace(series.maxPace, includeUnit: false),
            ]
          : [
              '${series.maxHr.round()}',
              '${((series.minHr + series.maxHr) / 2).round()}',
              '${series.minHr.round()}',
            ];
      final color = drawLeftPace ? tokens.pace : tokens.hr;
      for (var i = 0; i < 3; i++) {
        final y = plotRect.top + (plotRect.height / 2) * i;
        final tp = TextPainter(
          text: TextSpan(
            text: labels[i],
            style: TextStyle(
              color: color.withValues(alpha: 0.9),
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final x = math.max(4.0, plotRect.left - tp.width - 6);
        final dy = (y - tp.height / 2).clamp(2.0, plotRect.bottom - tp.height / 2);
        tp.paint(canvas, Offset(x, dy.toDouble()));
      }
    }

    if (drawRightHr) {
      final labels = [
        '${series.maxHr.round()}',
        '${((series.minHr + series.maxHr) / 2).round()}',
        '${series.minHr.round()}',
      ];
      for (var i = 0; i < 3; i++) {
        final y = plotRect.top + (plotRect.height / 2) * i;
        final tp = TextPainter(
          text: TextSpan(
            text: labels[i],
            style: TextStyle(
              color: tokens.hr.withValues(alpha: 0.9),
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final dy = (y - tp.height / 2).clamp(2.0, plotRect.bottom - tp.height / 2);
        tp.paint(canvas, Offset(plotRect.right + 6, dy.toDouble()));
      }
    }
  }

  void _drawXAxisTicks(Canvas canvas, Rect plotRect) {
    final totalSec = series.timeSec.isNotEmpty ? series.timeSec.last : 0;
    const steps = 5;
    for (var i = 0; i < steps; i++) {
      final frac = i / (steps - 1);
      final label = i == 0 ? '0:00' : formatDurationClock(totalSec * frac);
      final tp = TextPainter(
        text: TextSpan(
          text: label,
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
      } else if (i == steps - 1) {
        x = plotRect.right - tp.width;
      } else {
        x = plotRect.left + frac * plotRect.width - tp.width / 2;
      }
      tp.paint(canvas, Offset(x, plotRect.bottom + 5));
    }
  }

  @override
  bool shouldRepaint(covariant _LandscapeStaticPainter oldDelegate) {
    return oldDelegate.mode != mode ||
        oldDelegate.series != series ||
        oldDelegate.tokens != tokens ||
        oldDelegate.driftLabel != driftLabel ||
        oldDelegate.showXAxis != showXAxis;
  }
}

class _LandscapeOverlayPainter extends CustomPainter {
  _LandscapeOverlayPainter({
    required this.mode,
    required this.activeIndex,
    required this.series,
    required this.tokens,
    required this.padding,
  }) : super(repaint: activeIndex);

  final _LandscapePanelMode mode;
  final ValueNotifier<int?> activeIndex;
  final ChartSeriesData series;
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
        ..color = tokens.text.withValues(alpha: 0.78)
        ..strokeWidth = 1.3,
    );

    if (mode != _LandscapePanelMode.hrOnly) {
      final paceY = series.yForPace(series.paceSec[idx], plotRect);
      if (paceY != null) {
        _drawDot(canvas, Offset(x, paceY), tokens.pace);
      }
    }
    if (mode != _LandscapePanelMode.paceOnly && series.hasHr) {
      final hrVal = idx < series.hr.length ? series.hr[idx] : null;
      final hrY = series.yForHr(hrVal, plotRect);
      if (hrY != null) {
        _drawDot(canvas, Offset(x, hrY), tokens.hr);
      }
    }
  }

  void _drawDot(Canvas canvas, Offset center, Color color) {
    canvas.drawCircle(center, 4.5, Paint()..color = color);
    canvas.drawCircle(
      center,
      4.5,
      Paint()
        ..color = tokens.surface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _LandscapeOverlayPainter oldDelegate) {
    return oldDelegate.mode != mode ||
        oldDelegate.series != series ||
        oldDelegate.tokens != tokens;
  }
}

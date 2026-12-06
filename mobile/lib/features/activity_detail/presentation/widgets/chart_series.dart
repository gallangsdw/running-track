import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../home/domain/home_models.dart';
import '../../domain/activity_detail_models.dart';

/// Prepared telemetry series for portrait (adaptive-bucketed) and landscape
/// (full-detail) Pace, HR, and Elevation charts.
class ChartSeriesData {
  ChartSeriesData({
    required this.timeSec,
    required this.paceSec,
    required this.hr,
    required this.altM,
    required this.sourceIndices,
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
    this.bucketSeconds,
  });

  final List<int> timeSec;
  final List<double?> paceSec;
  final List<double?> hr;
  final List<double?> altM;
  final List<int> sourceIndices;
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
  final int? bucketSeconds;

  double cumulativeKmAt(int idx) {
    if (cumulativeKm.isEmpty) return 0;
    return cumulativeKm[idx.clamp(0, cumulativeKm.length - 1)];
  }

  /// Maps an original [ActivityStream] index back to the closest plotted point
  /// index in this series (important when [adaptiveBucket] is enabled).
  int? bucketIndexForSource(int? sourceIndex) {
    if (sourceIndex == null || sourceIndices.isEmpty) return null;
    if (sourceIndices.length == 1) return 0;

    var lo = 0;
    var hi = sourceIndices.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (sourceIndices[mid] < sourceIndex) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo > 0 &&
        (sourceIndices[lo - 1] - sourceIndex).abs() <=
            (sourceIndices[lo] - sourceIndex).abs()) {
      return lo - 1;
    }
    return lo;
  }

  static ChartSeriesData fromStream(
    ActivityStream stream, {
    bool adaptiveBucket = false,
    int? targetPaceMinSec,
    int? targetPaceMaxSec,
    DriftAnnotation? driftAnnotation,
  }) {
    final rawCount = [
      stream.timeSec.length,
      stream.paceSec.length,
    ].reduce(math.min);

    if (rawCount < 2) {
      return ChartSeriesData(
        timeSec: stream.timeSec.take(rawCount).toList(),
        paceSec: stream.paceSec.take(rawCount).toList(),
        hr: List.generate(
          rawCount,
          (i) => i < stream.hr.length ? stream.hr[i] : null,
        ),
        altM: List.generate(
          rawCount,
          (i) => i < stream.altM.length ? stream.altM[i] : null,
        ),
        sourceIndices: List.generate(rawCount, (i) => i),
        count: rawCount,
        hasHr: false,
        minPace: 200,
        maxPace: 500,
        minHr: 100,
        maxHr: 190,
        minAlt: 0,
        maxAlt: 10,
        computedElevGain: 0,
        cumulativeKm: const [],
        targetPaceMinSec: targetPaceMinSec,
        targetPaceMaxSec: targetPaceMaxSec,
      );
    }

    final rawCumKm = List<double>.filled(rawCount, 0);
    var elevGain = 0.0;
    double? prevAlt;
    for (var i = 0; i < rawCount; i++) {
      final p = stream.paceSec[i];
      if (i > 0) {
        final dt = math.max(0, stream.timeSec[i] - stream.timeSec[i - 1]);
        final paceForStep = (p != null && p > 90 && p < 900) ? p : 360.0;
        rawCumKm[i] = rawCumKm[i - 1] + (dt / paceForStep);
      }
      if (i < stream.altM.length) {
        final a = stream.altM[i];
        if (a != null && a.isFinite) {
          if (prevAlt != null && a > prevAlt) {
            elevGain += a - prevAlt;
          }
          prevAlt = a;
        }
      }
    }

    late final List<int> timeList;
    late final List<double?> paceList;
    late final List<double?> hrList;
    late final List<double?> altList;
    late final List<int> srcIndices;
    late final List<double> cumKm;
    int? appliedBucketSec;

    final startTime = stream.timeSec[0];
    final totalDuration = stream.timeSec[rawCount - 1] - startTime;

    if (adaptiveBucket && totalDuration > 0) {
      final candidateBucket = totalDuration < 900 ? 30 : 60;
      final bucketMap = <int, List<int>>{};
      for (var i = 0; i < rawCount; i++) {
        final rel = math.max(0, stream.timeSec[i] - startTime);
        final key = rel ~/ candidateBucket;
        (bucketMap[key] ??= <int>[]).add(i);
      }

      if (bucketMap.length >= 2) {
        appliedBucketSec = candidateBucket;
        final keys = bucketMap.keys.toList()..sort();
        timeList = <int>[];
        paceList = <double?>[];
        hrList = <double?>[];
        altList = <double?>[];
        srcIndices = <int>[];
        cumKm = <double>[];

        for (final key in keys) {
          final idxs = bucketMap[key]!;
          var timeSum = 0;
          var paceSum = 0.0;
          var paceCount = 0;
          var hrSum = 0.0;
          var hrCount = 0;
          var altSum = 0.0;
          var altCount = 0;

          for (final i in idxs) {
            timeSum += stream.timeSec[i];
            final p = stream.paceSec[i];
            if (p != null && p > 90 && p < 900) {
              paceSum += p;
              paceCount++;
            }
            if (i < stream.hr.length) {
              final h = stream.hr[i];
              if (h != null && h > 40 && h < 240) {
                hrSum += h;
                hrCount++;
              }
            }
            if (i < stream.altM.length) {
              final a = stream.altM[i];
              if (a != null && a.isFinite) {
                altSum += a;
                altCount++;
              }
            }
          }

          final midSrc = idxs[idxs.length ~/ 2];
          timeList.add((timeSum / idxs.length).round());
          paceList.add(paceCount > 0 ? paceSum / paceCount : null);
          hrList.add(hrCount > 0 ? hrSum / hrCount : null);
          altList.add(altCount > 0 ? altSum / altCount : null);
          srcIndices.add(midSrc);
          cumKm.add(rawCumKm[midSrc]);
        }
      }
    }

    if (appliedBucketSec == null) {
      timeList = stream.timeSec.sublist(0, rawCount);
      paceList = stream.paceSec.sublist(0, rawCount);
      hrList = List.generate(
        rawCount,
        (i) => i < stream.hr.length ? stream.hr[i] : null,
      );
      altList = List.generate(
        rawCount,
        (i) => i < stream.altM.length ? stream.altM[i] : null,
      );
      srcIndices = List.generate(rawCount, (i) => i);
      cumKm = rawCumKm;
    }

    final count = timeList.length;
    var pMin = double.infinity;
    var pMax = double.negativeInfinity;
    var hrMin = double.infinity;
    var hrMax = double.negativeInfinity;
    var aMin = double.infinity;
    var aMax = double.negativeInfinity;
    var hasHr = false;

    for (var i = 0; i < count; i++) {
      final p = paceList[i];
      if (p != null && p > 90 && p < 900) {
        if (p < pMin) pMin = p;
        if (p > pMax) pMax = p;
      }
      final h = hrList[i];
      if (h != null && h > 40 && h < 240) {
        hasHr = true;
        if (h < hrMin) hrMin = h;
        if (h > hrMax) hrMax = h;
      }
      final a = altList[i];
      if (a != null && a.isFinite) {
        if (a < aMin) aMin = a;
        if (a > aMax) aMax = a;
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

    return ChartSeriesData(
      timeSec: timeList,
      paceSec: paceList,
      hr: hrList,
      altM: altList,
      sourceIndices: srcIndices,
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
      bucketSeconds: appliedBucketSec,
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

/// Draws a continuous polyline with optional quadratic midpoint smoothing,
/// breaking segments whenever [ySelector] returns `null`.
void drawSeriesPolyline(
  Canvas canvas,
  Rect plotRect,
  ChartSeriesData series,
  Color color,
  double strokeWidth,
  double? Function(int index) ySelector, {
  bool smooth = true,
}) {
  final runs = <List<Offset>>[];
  var current = <Offset>[];

  for (var i = 0; i < series.count; i++) {
    final y = ySelector(i);
    if (y == null) {
      if (current.isNotEmpty) {
        runs.add(current);
        current = <Offset>[];
      }
      continue;
    }
    current.add(Offset(series.xForIndex(i, plotRect), y));
  }
  if (current.isNotEmpty) {
    runs.add(current);
  }

  final path = Path();
  for (final pts in runs) {
    if (pts.length == 1) {
      path.addOval(Rect.fromCircle(center: pts[0], radius: strokeWidth * 0.5));
      continue;
    }
    path.moveTo(pts[0].dx, pts[0].dy);
    if (!smooth || pts.length < 3) {
      for (var k = 1; k < pts.length; k++) {
        path.lineTo(pts[k].dx, pts[k].dy);
      }
    } else {
      for (var k = 1; k < pts.length - 1; k++) {
        final midX = (pts[k].dx + pts[k + 1].dx) / 2;
        final midY = (pts[k].dy + pts[k + 1].dy) / 2;
        path.quadraticBezierTo(pts[k].dx, pts[k].dy, midX, midY);
      }
      path.lineTo(pts.last.dx, pts.last.dy);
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

/// Draws a vertical or horizontal dashed line.
void drawChartDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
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

/// Draws the subtle elevation silhouette backdrop inside [plotRect].
void drawElevationBackdrop(
  Canvas canvas,
  Rect plotRect,
  ChartSeriesData series,
  AppColorTokens tokens, {
  required bool isPrimary,
  double fillAlpha = 0.14,
}) {
  if (series.altM.isEmpty) return;
  final fillPath = Path();
  final strokePath = Path();
  var started = false;
  var lastX = plotRect.left;
  final scale = isPrimary ? 0.88 : 0.65;

  for (var i = 0; i < series.count && i < series.altM.length; i++) {
    final alt = series.altM[i];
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
    Paint()..color = tokens.elev.withValues(alpha: isPrimary ? 0.25 : fillAlpha),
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

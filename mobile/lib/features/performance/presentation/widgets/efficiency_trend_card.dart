import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../domain/performance_models.dart';

class EfficiencyTrendCard extends StatelessWidget {
  const EfficiencyTrendCard({required this.points, super.key});

  final List<EfficiencyPoint> points;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final latest = points.isNotEmpty ? points.last : null;
    final first = points.length >= 2 ? points.first : null;
    final deltaPct = (latest != null && first != null && first.efficiencyFactor > 0)
        ? ((latest.efficiencyFactor - first.efficiencyFactor) /
                first.efficiencyFactor) *
            100
        : null;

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
                    'PACE PADA HR SAMA (EFFICIENCY FACTOR)',
                    style: TextStyle(
                      color: t.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                if (deltaPct != null)
                  Text(
                    '${deltaPct >= 0 ? '+' : ''}${deltaPct.toStringAsFixed(1)}%',
                    style: AppTheme.tabularNums(
                      TextStyle(
                        color: deltaPct >= 0 ? t.accent : t.hr,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (latest != null)
              Text(
                'EF terkini ${latest.efficiencyFactor.toStringAsFixed(2)}',
                style: AppTheme.tabularNums(
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
            const SizedBox(height: 12),
            if (points.length < 2)
              Text(
                'Diperlukan minimal 2 lari aerobik (≥ 30 menit dengan data HR) untuk melihat tren efisiensi aerobik.',
                style: TextStyle(color: t.muted, fontSize: 13, height: 1.4),
              )
            else
              SizedBox(
                height: 112,
                width: double.infinity,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _EfficiencyPainter(
                      points: points,
                      lineColor: t.accent,
                      gridColor: t.line,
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

class _EfficiencyPainter extends CustomPainter {
  const _EfficiencyPainter({
    required this.points,
    required this.lineColor,
    required this.gridColor,
  });

  final List<EfficiencyPoint> points;
  final Color lineColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    final values = points.map((p) => p.efficiencyFactor).toList();
    var minV = values.reduce(math.min);
    var maxV = values.reduce(math.max);
    final pad = math.max(0.05, (maxV - minV) * 0.2);
    minV -= pad;
    maxV += pad;
    final range = (maxV - minV).abs() < 1e-4 ? 1.0 : (maxV - minV);

    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      Paint()
        ..color = gridColor
        ..strokeWidth = 1,
    );

    final path = Path();
    final offsets = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      final x = (i / (points.length - 1)) * size.width;
      final y = size.height - ((values[i] - minV) / range) * size.height;
      final pt = Offset(x, y);
      offsets.add(pt);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final dotPaint = Paint()..color = lineColor;
    for (final pt in offsets) {
      canvas.drawCircle(pt, 3.5, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _EfficiencyPainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.lineColor != lineColor;
  }
}

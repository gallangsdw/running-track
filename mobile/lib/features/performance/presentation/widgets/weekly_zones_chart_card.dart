import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../domain/performance_models.dart';

class WeeklyZonesChartCard extends StatelessWidget {
  const WeeklyZonesChartCard({required this.weeks, super.key});

  final List<WeeklyZoneItem> weeks;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final totals = List<int>.filled(5, 0);
    for (final w in weeks) {
      final list = w.asList;
      for (var i = 0; i < 5; i++) {
        totals[i] += list[i];
      }
    }
    final grandTotal = totals.fold<int>(0, (a, b) => a + b);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'DISTRIBUSI INTENSITAS 5 ZONA MINGGUAN',
              style: TextStyle(
                color: t.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 12),
            if (weeks.isEmpty || grandTotal == 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Belum ada distribusi zona mingguan pada rentang ini.',
                  style: TextStyle(color: t.muted, fontSize: 13),
                ),
              )
            else ...[
              SizedBox(
                height: 118,
                width: double.infinity,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _WeeklyZonesPainter(weeks: weeks, tokens: t),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < 5; i++)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: t.zoneColor(i + 1),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Z${i + 1} ${((totals[i] / grandTotal) * 100).round()}%',
                          style: AppTheme.tabularNums(
                            TextStyle(
                              color: t.muted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WeeklyZonesPainter extends CustomPainter {
  const _WeeklyZonesPainter({required this.weeks, required this.tokens});

  final List<WeeklyZoneItem> weeks;
  final AppColorTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    if (weeks.isEmpty) return;

    final maxTotal = math.max(
      1,
      weeks.map((w) => w.total).reduce(math.max),
    );

    final slotWidth = size.width / weeks.length;
    final barWidth = math.max(4.0, slotWidth * 0.62);

    for (var i = 0; i < weeks.length; i++) {
      final w = weeks[i];
      if (w.total <= 0) continue;
      final left = i * slotWidth + (slotWidth - barWidth) / 2;
      final totalHeight = (w.total / maxTotal) * (size.height - 6);
      var currentBottom = size.height;

      final list = w.asList;
      for (var z = 0; z < 5; z++) {
        if (list[z] <= 0) continue;
        final segH = (list[z] / w.total) * totalHeight;
        final top = currentBottom - segH;
        canvas.drawRect(
          Rect.fromLTRB(left, top, left + barWidth, currentBottom),
          Paint()..color = tokens.zoneColor(z + 1),
        );
        currentBottom = top;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WeeklyZonesPainter oldDelegate) {
    return oldDelegate.weeks != weeks || oldDelegate.tokens != tokens;
  }
}

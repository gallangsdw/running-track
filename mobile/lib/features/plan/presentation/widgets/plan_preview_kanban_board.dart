import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/plan_models.dart';

class PlanPreviewKanbanBoard extends StatelessWidget {
  const PlanPreviewKanbanBoard({required this.preview, super.key});

  final BlockPreviewData preview;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final columns = _buildColumns();

    if (columns.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Belum ada sesi pada preview program.',
            style: TextStyle(color: t.muted, fontSize: 13),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < columns.length; i++) ...[
            _KanbanWeekColumn(column: columns[i]),
            if (i < columns.length - 1) const SizedBox(width: 12),
          ],
        ],
      ),
    );
  }

  List<_KanbanWeekColumnData> _buildColumns() {
    final allSessions = preview.allSessions;
    if (allSessions.isEmpty) return const [];

    if (preview.weeklySummary.isNotEmpty) {
      final summary = preview.weeklySummary;
      final columns = <_KanbanWeekColumnData>[];
      for (var i = 0; i < summary.length; i++) {
        final week = summary[i];
        final nextStart = i + 1 < summary.length ? summary[i + 1].startDate : null;
        final weekSessions = allSessions.where((s) {
          final afterStart = s.scheduledDate.compareTo(week.startDate) >= 0;
          final beforeNext =
              nextStart == null || s.scheduledDate.compareTo(nextStart) < 0;
          return afterStart && beforeNext;
        }).toList();

        if (weekSessions.isEmpty && i > 0) continue;

        columns.add(
          _KanbanWeekColumnData(
            weekIndex: week.weekIndex,
            phase: week.phase,
            isDeload: week.isDeload,
            startDate: week.startDate,
            plannedDistanceKm: week.plannedDistanceKm,
            sessions: weekSessions,
          ),
        );
      }
      if (columns.isNotEmpty) return columns;
    }

    // Fallback bila weeklySummary kosong: kelompokkan per 7 hari berdasarkan tanggal
    final sorted = List<PlannedSessionModel>.from(allSessions)
      ..sort((a, b) => a.scheduledDate.compareTo(b.scheduledDate));
    final columns = <_KanbanWeekColumnData>[];
    for (var i = 0; i < sorted.length; i += 7) {
      final chunk = sorted.sublist(
        i,
        i + 7 > sorted.length ? sorted.length : i + 7,
      );
      final totalKm = chunk.fold<double>(
        0,
        (sum, s) => sum + ((s.targetDistanceM ?? 0) / 1000.0),
      );
      columns.add(
        _KanbanWeekColumnData(
          weekIndex: (i ~/ 7) + 1,
          phase: chunk.first.phase,
          isDeload: false,
          startDate: chunk.first.scheduledDate,
          plannedDistanceKm: totalKm,
          sessions: chunk,
        ),
      );
    }
    return columns;
  }
}

class _KanbanWeekColumnData {
  const _KanbanWeekColumnData({
    required this.weekIndex,
    required this.phase,
    required this.isDeload,
    required this.startDate,
    required this.plannedDistanceKm,
    required this.sessions,
  });

  final int weekIndex;
  final String phase;
  final bool isDeload;
  final String startDate;
  final double plannedDistanceKm;
  final List<PlannedSessionModel> sessions;
}

class _KanbanWeekColumn extends StatelessWidget {
  const _KanbanWeekColumn({required this.column});

  final _KanbanWeekColumnData column;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final phaseColor = _phaseColor(t, column.phase);

    return Container(
      width: 236,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: t.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                'Minggu ${column.weekIndex}',
                style: AppTheme.tabularNums(
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: phaseColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _phaseLabel(column.phase),
                  style: TextStyle(
                    color: phaseColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (column.isDeload) ...[
                const SizedBox(width: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: t.warning.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Deload',
                    style: TextStyle(
                      color: t.warning,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Mulai ${formatShortYmdDate(column.startDate)} · ${column.plannedDistanceKm.toStringAsFixed(1)} km',
            style: AppTheme.tabularNums(
              TextStyle(
                color: t.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < column.sessions.length; i++) ...[
            _KanbanSessionCard(session: column.sessions[i]),
            if (i < column.sessions.length - 1) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  String _phaseLabel(String phase) {
    switch (phase) {
      case 'base':
        return 'Base';
      case 'build':
        return 'Build';
      case 'peak':
        return 'Peak';
      case 'taper':
        return 'Taper';
      case 'recovery':
        return 'Recovery';
      default:
        return phase;
    }
  }

  Color _phaseColor(AppColorTokens t, String phase) {
    switch (phase) {
      case 'base':
        return t.z2;
      case 'build':
        return t.pace;
      case 'peak':
        return t.z4;
      case 'taper':
        return t.accent;
      case 'recovery':
        return t.z1;
      default:
        return t.muted;
    }
  }
}

class _KanbanSessionCard extends StatelessWidget {
  const _KanbanSessionCard({required this.session});

  final PlannedSessionModel session;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final isRest = session.sessionType == 'rest';
    final stripeColor = _typeColor(t, session.sessionType);

    return Container(
      decoration: BoxDecoration(
        color: isRest ? t.bg.withValues(alpha: 0.55) : t.surface2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: t.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: stripeColor),
            Expanded(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          formatShortYmdDate(session.scheduledDate),
                          style: TextStyle(
                            color: t.muted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          _typeLabel(session.sessionType),
                          style: TextStyle(
                            color: stripeColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      session.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isRest ? t.muted : t.text,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (!isRest &&
                        (session.targetDistanceM != null ||
                            session.targetPaceMinSec != null)) ...[
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (session.targetDistanceM != null)
                            formatDistanceKm(
                              session.targetDistanceM,
                              decimals: 1,
                            ),
                          if (session.targetPaceMinSec != null)
                            formatPace(session.targetPaceMinSec),
                        ].join(' · '),
                        style: AppTheme.tabularNums(
                          TextStyle(
                            color: t.pace,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _typeColor(AppColorTokens t, String type) {
    switch (type) {
      case 'easy':
        return t.z2;
      case 'threshold':
        return t.z4;
      case 'interval':
        return t.z5;
      case 'long':
        return t.pace;
      case 'strength':
        return t.z3;
      case 'race':
        return t.accent;
      default:
        return t.line;
    }
  }

  String _typeLabel(String type) {
    switch (type) {
      case 'easy':
        return 'EASY';
      case 'threshold':
        return 'THRESHOLD';
      case 'interval':
        return 'INTERVAL';
      case 'long':
        return 'LONG';
      case 'strength':
        return 'STRENGTH';
      case 'race':
        return 'RACE';
      case 'rest':
        return 'REST';
      default:
        return type.toUpperCase();
    }
  }
}

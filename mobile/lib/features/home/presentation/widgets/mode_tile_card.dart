import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/home_models.dart';

class ModeTileCard extends StatelessWidget {
  const ModeTileCard({required this.modeTile, super.key});

  final HomeModeTile modeTile;

  @override
  Widget build(BuildContext context) {
    switch (modeTile.mode) {
      case 'training':
        return _TrainingModeCard(modeTile: modeTile);
      case 'recovery':
        return _RecoveryModeCard(modeTile: modeTile);
      case 'jeda':
        return _PauseModeCard(modeTile: modeTile);
      default:
        return _FreeModeCard(modeTile: modeTile);
    }
  }
}

class _FreeModeCard extends StatelessWidget {
  const _FreeModeCard({required this.modeTile});

  final HomeModeTile modeTile;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final suggestion = modeTile.dailySuggestion;
    final targetM = modeTile.weeklyTargetDistanceM ?? 20000;
    final currentM = modeTile.weeklyDistanceM;
    final progress = targetM > 0 ? (currentM / targetM).clamp(0.0, 1.0) : 0.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'SARAN HARI INI',
              style: TextStyle(
                color: t.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              suggestion?.title ?? 'Easy · Lari santai terukur',
              style: AppTheme.tabularNums(
                const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Minggu ini ${_fmtKmShort(currentM)} / ${_fmtKmShort(targetM)} km',
              style: AppTheme.tabularNums(
                TextStyle(color: t.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: t.surface2,
                color: t.accent,
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () => context.go('/plan'),
              style: OutlinedButton.styleFrom(
                backgroundColor: t.surface2,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              child: const Text('Punya event? Buat program'),
            ),
          ],
        ),
      ),
    );
  }

  String _fmtKmShort(int meters) {
    final km = meters / 1000.0;
    if ((km - km.roundToDouble()).abs() < 0.05) {
      return km.round().toString();
    }
    return km.toStringAsFixed(1);
  }
}

class _TrainingModeCard extends StatelessWidget {
  const _TrainingModeCard({required this.modeTile});

  final HomeModeTile modeTile;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final block = modeTile.block;
    final nextSession = modeTile.nextSession;

    final eyebrowParts = <String>[
      if (nextSession != null) _schedulePrefix(nextSession.scheduledDate),
      if (block?.currentWeek != null && block?.totalWeeks != null)
        'MINGGU ${block!.currentWeek}/${block.totalWeeks}',
      if (nextSession != null) nextSession.phase.toUpperCase(),
    ];
    final eyebrow = eyebrowParts.isEmpty
        ? (block?.eventName.toUpperCase() ?? 'PROGRAM LATIHAN')
        : eyebrowParts.join(' · ');

    final pct = (block?.progressPct ?? 0).clamp(0, 100).toDouble();
    final finishText = block?.estimatedFinishSec != null
        ? ' · Est. finish ${formatEstimatedFinish(block!.estimatedFinishSec)}'
        : (block?.daysUntilEvent != null ? ' · H-${block!.daysUntilEvent}' : '');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              eyebrow,
              style: TextStyle(
                color: t.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              nextSession?.title ?? block?.eventName ?? 'Sesi Latihan Berikutnya',
              style: AppTheme.tabularNums(
                const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Event ${pct.round()}%$finishText',
              style: AppTheme.tabularNums(
                TextStyle(color: t.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: pct / 100.0,
                minHeight: 5,
                backgroundColor: t.surface2,
                color: t.accent,
              ),
            ),
            if (modeTile.apparelSuggestions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: modeTile.apparelSuggestions
                    .map(
                      (item) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: t.surface2,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: t.line),
                        ),
                        child: Text(
                          item.name,
                          style: TextStyle(
                            color: t.text,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => context.go('/plan'),
              child: const Text('Lihat sesi'),
            ),
          ],
        ),
      ),
    );
  }

  String _schedulePrefix(String ymd) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime.tryParse('${ymd}T00:00:00');
    if (target == null) return ymd;
    final diff = target.difference(today).inDays;
    if (diff == 0) return 'HARI INI';
    if (diff == 1) return 'BESOK';
    return formatDateShort(target).toUpperCase();
  }
}

class _RecoveryModeCard extends StatelessWidget {
  const _RecoveryModeCard({required this.modeTile});

  final HomeModeTile modeTile;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final block = modeTile.block;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.spa_rounded, color: t.z2, size: 20),
                const SizedBox(width: 8),
                Text(
                  'MODE RECOVERY PASCA-RACE',
                  style: TextStyle(
                    color: t.z2,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              block != null
                  ? 'Pemulihan setelah ${block.eventName}'
                  : 'Masa pemulihan pasca-race aktif',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              block?.recoveryEndDate != null
                  ? 'Intensitas dibatasi ke Easy/Rest hingga ${block!.recoveryEndDate}.'
                  : 'Fokus tidur, hidrasi, dan lari santai ringan.',
              style: TextStyle(color: t.muted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _PauseModeCard extends StatelessWidget {
  const _PauseModeCard({required this.modeTile});

  final HomeModeTile modeTile;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final reasonMap = {
      'injury': 'Cedera',
      'sick': 'Sakit',
      'busy': 'Sibuk',
    };
    final reasonLabel =
        reasonMap[modeTile.pause?.reason] ?? modeTile.pause?.reason ?? 'Jeda';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.pause_circle_outline_rounded, color: t.warning),
                const SizedBox(width: 8),
                Text(
                  'MODE JEDA · $reasonLabel',
                  style: TextStyle(
                    color: t.warning,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Target harian dibekukan tanpa penalti',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              modeTile.pause?.plannedEndDate != null
                  ? 'Estimasi kembali: ${modeTile.pause!.plannedEndDate}. Lari yang masuk tetap dicatat sebagai Tambahan.'
                  : 'Aktivitas yang masuk selama jeda dicatat sebagai Tambahan.',
              style: TextStyle(color: t.muted, fontSize: 12.5, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

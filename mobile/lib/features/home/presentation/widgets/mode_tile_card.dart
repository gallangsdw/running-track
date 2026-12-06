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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '7 HARI TERAKHIR · MODE FREE',
                  style: TextStyle(
                    color: t.muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                TextButton(
                  onPressed: () => context.go('/plan'),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'Buat Plan →',
                    style: TextStyle(
                      color: t.accent,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    label: 'Volume',
                    value: formatDistanceKm(modeTile.weeklyDistanceM),
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    label: 'Durasi',
                    value: formatDuration(modeTile.weeklyDurationSec),
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    label: 'Beban · Sesi',
                    value: '${modeTile.weeklyLoad} · ${modeTile.weeklyRunCount}x',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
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

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (block?.daysUntilEvent != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: t.accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'H-${block!.daysUntilEvent}',
                      style: AppTheme.tabularNums(
                        TextStyle(
                          color: t.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    block?.eventName ?? 'Blok Latihan Aktif',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (nextSession != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: t.surface2,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: t.line),
                    ),
                    child: Text(
                      nextSession.phase.toUpperCase(),
                      style: TextStyle(
                        color: t.muted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (nextSession != null) ...[
              Text(
                'Sesi Terdekat · ${nextSession.scheduledDate}',
                style: TextStyle(
                  color: t.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nextSession.title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _buildSessionTargetText(nextSession),
                          style: AppTheme.tabularNums(
                            TextStyle(color: t.pace, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: () => context.go('/plan'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    child: const Text('Lihat sesi'),
                  ),
                ],
              ),
            ] else ...[
              Text(
                'Tidak ada sesi terjadwal terdekat.',
                style: TextStyle(color: t.muted, fontSize: 13),
              ),
            ],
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
          ],
        ),
      ),
    );
  }

  String _buildSessionTargetText(HomeNextSessionInfo s) {
    final parts = <String>[];
    if (s.targetDistanceM != null && s.targetDistanceM! > 0) {
      parts.add(formatDistanceKm(s.targetDistanceM));
    }
    if (s.targetPaceMinSec != null && s.targetPaceMaxSec != null) {
      parts.add(
        '${formatPace(s.targetPaceMinSec, includeUnit: false)}–${formatPace(s.targetPaceMaxSec)}',
      );
    } else if (s.targetDurationSec != null && s.targetDurationSec! > 0) {
      parts.add(formatDuration(s.targetDurationSec));
    }
    return parts.isEmpty ? s.sessionType.toUpperCase() : parts.join(' · ');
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

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: t.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: AppTheme.tabularNums(
            const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

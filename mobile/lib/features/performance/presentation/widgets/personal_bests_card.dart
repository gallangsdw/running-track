import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/performance_models.dart';

class PersonalBestsCard extends StatelessWidget {
  const PersonalBestsCard({required this.items, super.key});

  final List<PersonalBestItem> items;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'REKOR PERSONAL BEST (PB)',
              style: TextStyle(
                color: t.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 10),
            if (items.isEmpty)
              Text(
                'Belum ada rekor PB yang tercatat.',
                style: TextStyle(color: t.muted, fontSize: 13),
              )
            else
              ...items.map((pb) {
                final hasRecord = pb.elapsedSec != null && pb.activityId != null;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: t.surface2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: t.line),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      dense: true,
                      onTap: hasRecord
                          ? () => context.push('/activities/${pb.activityId}')
                          : null,
                      leading: Container(
                        width: 44,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: hasRecord
                              ? t.accent.withValues(alpha: 0.14)
                              : t.surface,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          pb.distanceBucket.toUpperCase(),
                          style: TextStyle(
                            color: hasRecord ? t.accent : t.muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      title: Text(
                        pb.label,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      subtitle: Text(
                        pb.achievedAt != null
                            ? '${formatDateShort(pb.achievedAt!)} · ${formatPace(pb.paceSecPerKm)}'
                            : 'Belum tercatat',
                        style: AppTheme.tabularNums(
                          TextStyle(color: t.muted, fontSize: 12),
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            pb.elapsedSec != null
                                ? formatDurationClock(pb.elapsedSec)
                                : '—',
                            style: AppTheme.tabularNums(
                              TextStyle(
                                color: hasRecord ? t.text : t.muted,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (hasRecord) ...[
                            const SizedBox(width: 4),
                            Icon(Icons.chevron_right, color: t.muted, size: 18),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

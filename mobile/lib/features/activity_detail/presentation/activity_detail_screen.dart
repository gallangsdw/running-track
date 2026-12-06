import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../data/activity_detail_repository.dart';
import '../domain/activity_detail_models.dart';
import 'widgets/activity_chart.dart';
import 'widgets/activity_notes_gear_card.dart';
import 'widgets/activity_route_map.dart';
import 'widgets/lap_table_card.dart';
import 'widgets/technical_details_section.dart';
import 'widgets/why_impact_sheet.dart';
import 'widgets/zone_distribution_card.dart';

class ActivityDetailScreen extends ConsumerStatefulWidget {
  const ActivityDetailScreen({required this.activityId, super.key});

  final String activityId;

  @override
  ConsumerState<ActivityDetailScreen> createState() =>
      _ActivityDetailScreenState();
}

class _ActivityDetailScreenState extends ConsumerState<ActivityDetailScreen> {
  final ValueNotifier<int?> _activeIndex = ValueNotifier<int?>(null);

  ActivityDetail? _detail;
  ActivityStream? _stream;
  List<GearOption> _availableGears = const [];
  bool _loading = true;
  bool _savingEdit = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _activeIndex.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final repo = ref.read(activityDetailRepositoryProvider);

    // 1. Baca cache Drift terlebih dahulu untuk render instan.
    final cachedResults = await Future.wait([
      repo.loadCachedDetail(widget.activityId),
      repo.loadCachedStream(widget.activityId),
    ]);
    if (!mounted) return;

    final cachedDetail = cachedResults[0] as ActivityDetail?;
    final cachedStream = cachedResults[1] as ActivityStream?;
    if (cachedDetail != null || cachedStream != null) {
      setState(() {
        _detail = cachedDetail ?? _detail;
        _stream = cachedStream ?? _stream;
        _loading = cachedDetail == null;
      });
    }

    // 2. Refresh detail + stream mobile (LTTB ~450 titik) + daftar gear.
    try {
      final detailFuture = repo.fetchDetail(widget.activityId);
      final streamFuture = repo.fetchMobileStream(widget.activityId);
      final gearsFuture =
          repo.fetchAvailableGears().catchError((_) => const <GearOption>[]);

      final freshDetail = await detailFuture;
      final freshStream = await streamFuture;
      final gears = await gearsFuture;

      if (!mounted) return;
      setState(() {
        _detail = freshDetail;
        _stream = freshStream;
        _availableGears = gears;
        _loading = false;
        _errorMessage = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_detail == null) {
          _errorMessage = extractApiErrorMessage(error);
        }
      });
    }
  }

  Future<void> _saveNotesAndGears(String? notes, List<String> gearIds) async {
    setState(() => _savingEdit = true);
    try {
      final updated = await ref
          .read(activityDetailRepositoryProvider)
          .updateActivity(
            widget.activityId,
            notes: notes,
            gearIds: gearIds,
          );
      if (!mounted) return;
      setState(() => _detail = updated);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(extractApiErrorMessage(error))),
      );
    } finally {
      if (mounted) {
        setState(() => _savingEdit = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final detail = _detail;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          detail != null ? formatDateShort(detail.startedAt) : 'Detail Lari',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: _loading && detail == null
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null && detail == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: t.hr),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _loadData,
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  color: t.accent,
                  onRefresh: _loadData,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                    children: [
                      if (detail != null) ...[
                        _HeaderSummaryCard(detail: detail),
                        const SizedBox(height: 12),
                        if (detail.impactAnalysis != null) ...[
                          _ImpactSummaryCard(detail: detail),
                          const SizedBox(height: 12),
                        ],
                      ],
                      if (_stream != null) ...[
                        ActivityInteractiveChart(
                          stream: _stream!,
                          activeIndex: _activeIndex,
                          targetPaceMinSec:
                              detail?.plannedSession?.targetPaceMinSec,
                          targetPaceMaxSec:
                              detail?.plannedSession?.targetPaceMaxSec,
                          driftAnnotation:
                              detail?.impactAnalysis?.driftAnnotation,
                        ),
                        const SizedBox(height: 12),
                        ActivityRouteMap(
                          stream: _stream!,
                          activeIndex: _activeIndex,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (detail != null) ...[
                        ZoneDistributionCard(
                          zoneSeconds: detail.zoneSeconds,
                          isEstimated: detail.isEstimated,
                        ),
                        if (detail.laps.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          LapTableCard(laps: detail.laps),
                        ],
                        const SizedBox(height: 12),
                        TechnicalDetailsSection(detail: detail),
                        const SizedBox(height: 12),
                        ActivityNotesGearCard(
                          detail: detail,
                          availableGears: _availableGears,
                          saving: _savingEdit,
                          onSave: _saveNotesAndGears,
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }
}

class _HeaderSummaryCard extends StatelessWidget {
  const _HeaderSummaryCard({required this.detail});

  final ActivityDetail detail;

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
              children: [
                Expanded(
                  child: Text(
                    formatDateFull(detail.startedAt),
                    style: TextStyle(
                      color: t.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (detail.isEstimated)
                  _PillBadge(label: 'Perkiraan', color: t.warning),
                ...detail.pbBadges.map(
                  (pb) => Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: _PillBadge(
                      label: 'PB ${pb.toUpperCase()}',
                      color: t.accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Jarak',
                        style: TextStyle(
                          color: t.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatDistanceKm(detail.distanceM),
                        style: AppTheme.tabularNums(
                          const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            height: 1.05,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pace',
                        style: TextStyle(
                          color: t.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatPace(detail.avgPaceSec),
                        style: AppTheme.tabularNums(
                          TextStyle(
                            color: t.pace,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Divider(color: t.line, height: 1),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _MiniInfo(
                    label: 'Durasi Gerak',
                    value: formatDuration(detail.movingSec),
                  ),
                ),
                if (detail.avgHr != null)
                  Expanded(
                    child: _MiniInfo(
                      label: 'Avg HR',
                      value: '${detail.avgHr} bpm',
                      color: t.hr,
                    ),
                  ),
                Expanded(
                  child: _MiniInfo(
                    label: 'Elevasi',
                    value: formatElevation(detail.elevGainM),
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

class _ImpactSummaryCard extends StatelessWidget {
  const _ImpactSummaryCard({required this.detail});

  final ActivityDetail detail;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final impact = detail.impactAnalysis!;
    final levelColor = t.impactLevelColor(impact.level);

    return Card(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border(left: BorderSide(color: levelColor, width: 4)),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _PillBadge(label: impact.levelLabel, color: levelColor),
                const SizedBox(width: 8),
                _PillBadge(label: impact.verdictLabel, color: t.text),
                const Spacer(),
                ActionChip(
                  onPressed: () => showWhyImpactSheet(context, impact: impact),
                  avatar: Icon(
                    Icons.help_outline_rounded,
                    size: 16,
                    color: t.accent,
                  ),
                  label: Text(
                    'Kenapa?',
                    style: TextStyle(
                      color: t.accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  backgroundColor: t.accent.withValues(alpha: 0.12),
                  side: BorderSide(color: t.accent.withValues(alpha: 0.4)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              impact.headline,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              impact.summary,
              style: TextStyle(color: t.muted, fontSize: 13.5, height: 1.45),
            ),
            const SizedBox(height: 10),
            Text(
              'Estimasi waktu pulih: ${formatRecoveryHours(impact.recoveryHours)}',
              style: AppTheme.tabularNums(
                TextStyle(
                  color: t.text,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PillBadge extends StatelessWidget {
  const _PillBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MiniInfo extends StatelessWidget {
  const _MiniInfo({
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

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
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTheme.tabularNums(
            TextStyle(
              color: color ?? t.text,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

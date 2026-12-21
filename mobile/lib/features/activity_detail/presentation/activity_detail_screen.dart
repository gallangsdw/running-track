import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
    final isStrength = detail?.isStrength == true;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          detail != null
              ? '${formatDateShort(detail.startedAt)} · ${detail.displayRunType}'
              : 'Detail Aktivitas',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        actions: [
          if (detail != null)
            IconButton(
              tooltip: 'Catatan & Gear',
              onPressed: _savingEdit
                  ? null
                  : () => ActivityNotesGearCard.openEditor(
                        context,
                        detail: detail,
                        availableGears: _availableGears,
                        onSave: _saveNotesAndGears,
                      ),
              icon: const Icon(Icons.more_horiz_rounded),
            ),
        ],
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
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
                    children: [
                      if (detail != null) ...[
                        // 1. Ringkasan 3 Kolom (Jarak · Pace · Dampak)
                        _TopSummaryRow(detail: detail),
                        const SizedBox(height: 12),

                        // 2. Strip 4 Metrik Sekunder (Waktu · HR rata/maks · Elevasi · Cadence)
                        _SecondaryMetricsStrip(detail: detail),
                        const SizedBox(height: 12),
                      ],

                      // 3. Peta Rute tersinkron scrubber (khusus lari)
                      if (_stream != null && !isStrength) ...[
                        ActivityRouteMap(
                          stream: _stream!,
                          activeIndex: _activeIndex,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 12),
                      ],

                      // 4. Sesi Rencana Tertaut (jika ada)
                      if (detail != null && detail.plannedSession != null) ...[
                        _LinkedPlannedSessionCard(
                          plannedSession: detail.plannedSession!,
                        ),
                        const SizedBox(height: 12),
                      ],

                      // 5. Kartu Dampak (di bawah peta)
                      if (detail != null && detail.impactAnalysis != null) ...[
                        _ImpactSummaryCard(detail: detail),
                        const SizedBox(height: 18),
                      ],

                      // 6. Grafik (3 panel untuk lari, hanya Detak Jantung untuk strength)
                      if (_stream != null) ...[
                        _SectionLabel(
                          isStrength ? 'GRAFIK DETAK JANTUNG' : 'GRAFIK',
                        ),
                        const SizedBox(height: 8),
                        ActivityInteractiveChart(
                          stream: _stream!,
                          activeIndex: _activeIndex,
                          isStrength: isStrength,
                          activityTitle: detail != null
                              ? '${formatDateShort(detail.startedAt)} · ${detail.displayRunType}'
                              : null,
                          avgPaceSec: detail?.avgPaceSec,
                          avgHr: detail?.avgHr,
                          maxHr: detail?.maxHr,
                          elevGainM: detail?.elevGainM,
                          hrDriftPct: detail?.hrDriftPct,
                          targetPaceMinSec:
                              detail?.plannedSession?.targetPaceMinSec,
                          targetPaceMaxSec:
                              detail?.plannedSession?.targetPaceMaxSec,
                          driftAnnotation:
                              detail?.impactAnalysis?.driftAnnotation,
                        ),
                        const SizedBox(height: 18),
                      ],

                      if (detail != null) ...[
                        // 7. Distribusi Zona (Bar 1 Baris)
                        _SectionLabel('DISTRIBUSI ZONA'),
                        const SizedBox(height: 8),
                        ZoneDistributionCard(
                          zoneSeconds: detail.zoneSeconds,
                          isEstimated: detail.isEstimated,
                          zoneBoundaries: detail.zoneBoundaries,
                          onConfigureZones: () =>
                              context.push('/onboarding/zones'),
                        ),

                        // 8. Tabel Lap / Split (5 lap pertama + lipat sisanya, khusus lari)
                        if (detail.laps.isNotEmpty && !isStrength) ...[
                          const SizedBox(height: 18),
                          _SectionLabel('LAP / SPLIT'),
                          const SizedBox(height: 8),
                          LapTableCard(laps: detail.laps),
                        ],

                        // 8. Akordeon Detail teknis & Penjelasan
                        const SizedBox(height: 18),
                        _SectionLabel('DETAIL TEKNIS & PENJELASAN'),
                        const SizedBox(height: 8),
                        TechnicalDetailsSection(detail: detail),

                        // 9. Catatan & Gear
                        const SizedBox(height: 14),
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Text(
      text,
      style: TextStyle(
        color: t.muted,
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.7,
      ),
    );
  }
}

class _TopSummaryRow extends StatelessWidget {
  const _TopSummaryRow({required this.detail});

  final ActivityDetail detail;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final impact = detail.impactAnalysis;
    final levelColor = impact != null
        ? t.impactLevelColor(impact.level)
        : t.muted;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: _TopCol(
              value: detail.isStrength
                  ? formatDuration(detail.movingSec)
                  : formatDistanceKm(detail.distanceM, decimals: 1),
              label: detail.isStrength ? 'Durasi' : 'Jarak',
              valueStyle: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Expanded(
            flex: 4,
            child: _TopCol(
              value: detail.isStrength
                  ? (detail.avgHr != null ? '${detail.avgHr} bpm' : '—')
                  : formatPace(detail.avgPaceSec),
              label: detail.isStrength ? 'HR Rata' : 'Pace',
              valueStyle: TextStyle(
                color: detail.isStrength ? t.hr : t.pace,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: _TopCol(
              value: impact?.shortLevelLabel ?? '—',
              label: 'Dampak',
              valueStyle: TextStyle(
                color: levelColor,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopCol extends StatelessWidget {
  const _TopCol({
    required this.value,
    required this.label,
    required this.valueStyle,
  });

  final String value;
  final String label;
  final TextStyle valueStyle;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.tabularNums(valueStyle),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            color: t.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SecondaryMetricsStrip extends StatelessWidget {
  const _SecondaryMetricsStrip({required this.detail});

  final ActivityDetail detail;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hrText = detail.avgHr != null
        ? (detail.maxHr != null
            ? '${detail.avgHr} / ${detail.maxHr}'
            : '${detail.avgHr}')
        : '—';

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: detail.isStrength
              ? [
                  Expanded(
                    child: _StripItem(
                      value: formatDurationClock(detail.movingSec),
                      label: 'Waktu Aktif',
                    ),
                  ),
                  Expanded(
                    child: _StripItem(
                      value: formatDurationClock(detail.elapsedSec),
                      label: 'Total Durasi',
                    ),
                  ),
                  Expanded(
                    child: _StripItem(
                      value: hrText,
                      label: 'HR rata / maks',
                      valueColor: detail.avgHr != null ? t.hr : t.muted,
                    ),
                  ),
                  Expanded(
                    child: _StripItem(
                      value: detail.hrtss != null
                          ? detail.hrtss!.round().toString()
                          : '—',
                      label: 'Beban (hrTSS)',
                      valueColor: detail.hrtss != null ? t.fatigue : t.muted,
                    ),
                  ),
                ]
              : [
                  Expanded(
                    child: _StripItem(
                      value: formatDurationClock(detail.movingSec),
                      label: 'Waktu',
                    ),
                  ),
                  Expanded(
                    child: _StripItem(
                      value: hrText,
                      label: 'HR rata / maks',
                      valueColor: detail.avgHr != null ? t.hr : t.muted,
                    ),
                  ),
                  Expanded(
                    child: _StripItem(
                      value: formatElevation(detail.elevGainM),
                      label: 'Elevasi',
                    ),
                  ),
                  Expanded(
                    child: _StripItem(
                      value: detail.avgCadence != null
                          ? '${detail.avgCadence}'
                          : '—',
                      label: 'Cadence',
                    ),
                  ),
                ],
        ),
      ),
    );
  }
}

class _LinkedPlannedSessionCard extends StatelessWidget {
  const _LinkedPlannedSessionCard({required this.plannedSession});

  final PlannedSessionSummary plannedSession;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final isStrength = plannedSession.sessionType == 'strength';
    final subParts = <String>[
      if (!isStrength && plannedSession.targetDistanceM != null)
        formatDistanceKm(plannedSession.targetDistanceM, decimals: 1),
      if (plannedSession.targetDurationSec != null)
        formatDuration(plannedSession.targetDurationSec),
      if (plannedSession.targetHrMin != null &&
          plannedSession.targetHrMax != null)
        '${plannedSession.targetHrMin}–${plannedSession.targetHrMax} bpm',
    ];

    return Card(
      child: ListTile(
        onTap: () => context.push('/plan/sessions/${plannedSession.id}'),
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: (isStrength ? t.fatigue : t.pace).withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            isStrength
                ? Icons.fitness_center_rounded
                : Icons.directions_run_rounded,
            size: 18,
            color: isStrength ? t.fatigue : t.pace,
          ),
        ),
        title: Text(
          plannedSession.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          subParts.isNotEmpty
              ? 'Sesi Rencana · ${subParts.join(' · ')}'
              : 'Lihat detail sesi rencana',
          style: AppTheme.tabularNums(
            TextStyle(color: t.muted, fontSize: 12),
          ),
        ),
        trailing: Icon(Icons.chevron_right, color: t.muted),
      ),
    );
  }
}

class _StripItem extends StatelessWidget {
  const _StripItem({
    required this.value,
    required this.label,
    this.valueColor,
  });

  final String value;
  final String label;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.tabularNums(
            TextStyle(
              color: valueColor ?? t.text,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: t.muted,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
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
    final nextSession = detail.nextPlannedSession;

    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: levelColor.withValues(alpha: 0.7),
          width: 1.4,
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'DAMPAK',
                style: TextStyle(
                  color: t.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                ),
              ),
              const Spacer(),
              _PillBadge(label: impact.verdictLabel, color: t.pace),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Beban ${impact.shortLevelLabel.toLowerCase()} · Pulih ${formatRecoveryHours(impact.recoveryHours)}',
            style: AppTheme.tabularNums(
              const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            impact.summary,
            style: TextStyle(color: t.muted, fontSize: 13.5, height: 1.45),
          ),
          if (nextSession != null) ...[
            const SizedBox(height: 10),
            Text(
              'Besok: ${nextSession.title}',
              style: TextStyle(
                color: t.text,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                onPressed: () => showWhyImpactSheet(context, impact: impact),
                label: Text(
                  'Kenapa?',
                  style: TextStyle(
                    color: t.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                backgroundColor: t.accent.withValues(alpha: 0.14),
                side: BorderSide(color: t.accent.withValues(alpha: 0.5)),
              ),
              ActionChip(
                onPressed: () => context.push('/onboarding/zones'),
                label: Text(
                  'Atur zona',
                  style: TextStyle(
                    color: t.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                backgroundColor: t.surface2,
                side: BorderSide(color: t.line),
              ),
              if (detail.isEstimated)
                _PillBadge(label: 'Perkiraan', color: t.warning),
            ],
          ),
        ],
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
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

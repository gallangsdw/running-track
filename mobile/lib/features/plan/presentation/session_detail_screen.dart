import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../data/plan_repository.dart';
import '../domain/plan_models.dart';
import 'plan_controller.dart';

class SessionDetailScreen extends ConsumerStatefulWidget {
  const SessionDetailScreen({required this.sessionId, super.key});

  final String sessionId;

  @override
  ConsumerState<SessionDetailScreen> createState() =>
      _SessionDetailScreenState();
}

class _SessionDetailScreenState extends ConsumerState<SessionDetailScreen> {
  SessionDetailData? _detail;
  bool _loading = true;
  bool _savingNotes = false;
  bool _updatingStatus = false;
  String? _errorMessage;
  final Set<int> _checkedSegmentIndices = <int>{};
  final _notesController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      final data =
          await ref.read(planRepositoryProvider).fetchSessionDetail(widget.sessionId);
      if (!mounted) return;
      _notesController.text = data.session.notes ?? '';
      setState(() {
        _detail = data;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = extractApiErrorMessage(error);
      });
    }
  }

  Future<void> _saveNotes() async {
    setState(() => _savingNotes = true);
    try {
      final updated = await ref.read(planRepositoryProvider).updateSession(
            widget.sessionId,
            notes: _notesController.text.trim(),
          );
      if (!mounted) return;
      setState(() {
        _detail = SessionDetailData(
          session: updated,
          linkedActivity: _detail?.linkedActivity,
          apparelSuggestions: _detail?.apparelSuggestions ?? const [],
        );
        _savingNotes = false;
      });
      ref.read(planControllerProvider.notifier).refresh();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Catatan sesi tersimpan.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _savingNotes = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(extractApiErrorMessage(error))),
      );
    }
  }

  Future<void> _updateStatus(String status) async {
    setState(() => _updatingStatus = true);
    try {
      final updated = await ref.read(planRepositoryProvider).updateSession(
            widget.sessionId,
            status: status,
          );
      if (!mounted) return;
      setState(() {
        _detail = SessionDetailData(
          session: updated,
          linkedActivity: _detail?.linkedActivity,
          apparelSuggestions: _detail?.apparelSuggestions ?? const [],
        );
        _updatingStatus = false;
      });
      ref.read(planControllerProvider.notifier).refresh();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Status sesi diperbarui.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _updatingStatus = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(extractApiErrorMessage(error))),
      );
    }
  }

  String _formatPaceRange(int? minSec, int? maxSec) {
    if (minSec != null && maxSec != null) {
      return '${formatPace(minSec, includeUnit: false)}–${formatPace(maxSec)}';
    }
    if (minSec != null) return formatPace(minSec);
    if (maxSec != null) return formatPace(maxSec);
    return 'Bebas / santai';
  }

  String _formatHrRange(int? minHr, int? maxHr) {
    if (minHr != null && maxHr != null) return '$minHr–$maxHr bpm';
    if (minHr != null) return '≥ $minHr bpm';
    if (maxHr != null) return '≤ $maxHr bpm';
    return '—';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final detail = _detail;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Detail Sesi',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null && detail == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_errorMessage!, style: TextStyle(color: t.hr)),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _load,
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    _buildHeaderCard(t, detail!.session),
                    const SizedBox(height: 12),
                    _buildTargetsCard(t, detail.session),
                    if (detail.session.segments.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _buildSegmentsCard(t, detail.session),
                    ],
                    if (detail.apparelSuggestions.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _buildApparelCard(t, detail.apparelSuggestions),
                    ],
                    if (detail.linkedActivity != null) ...[
                      const SizedBox(height: 12),
                      _buildLinkedActivityCard(
                        t,
                        detail.session,
                        detail.linkedActivity!,
                      ),
                    ],
                    const SizedBox(height: 12),
                    _buildStatusActionsCard(t, detail.session),
                    const SizedBox(height: 12),
                    _buildNotesCard(t),
                  ],
                ),
    );
  }

  Widget _buildHeaderCard(AppColorTokens t, PlannedSessionModel session) {
    final typeColor = session.sessionType == 'strength'
        ? t.fatigue
        : session.sessionType == 'rest'
            ? t.muted
            : t.pace;
    final notesText = session.notes?.trim() ?? '';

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
                    '${formatShortYmdDate(session.scheduledDate).toUpperCase()} · ${session.phaseLabel.toUpperCase()}',
                    style: TextStyle(
                      color: t.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _buildSegmentBadge(
                  label: session.sessionTypeLabel,
                  color: typeColor,
                ),
                const SizedBox(width: 6),
                _buildSegmentBadge(
                  label: session.statusLabel,
                  color: t.accent,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              session.title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            if (notesText.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.surface2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: t.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'FOKUS & PANDUAN SESI',
                      style: TextStyle(
                        color: t.muted,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      notesText,
                      style: TextStyle(
                        color: t.text,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTargetsCard(AppColorTokens t, PlannedSessionModel session) {
    if (session.sessionType == 'rest') {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PEMULIHAN & ISTIRAHAT',
                style: TextStyle(
                  color: t.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Hari istirahat aktif untuk pemulihan otot, tidur berkualitas, dan menjaga kesiapan sebelum sesi berikutnya.',
                style: TextStyle(
                  color: t.text,
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (session.sessionType == 'strength') {
      final coreSegments = session.segments
          .where((s) => s.sets != null || s.reps != null)
          .toList();
      final totalSets = coreSegments.fold<int>(
        0,
        (sum, s) => sum + (s.sets ?? 0),
      );
      final equipmentList = session.segments
          .map((s) => s.equipmentLabel)
          .whereType<String>()
          .toSet()
          .toList();
      final equipmentSummary = equipmentList.isNotEmpty
          ? equipmentList.join(' & ')
          : 'Dumbbell & Bodyweight';
      final focusAreas = session.segments
          .where((s) => s.category != 'warmup' && s.category != 'cooldown')
          .map((s) => s.categoryLabel)
          .whereType<String>()
          .toSet()
          .toList();

      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _buildMetricItem(
                      t,
                      label: 'ESTIMASI DURASI',
                      value: session.targetDurationSec != null
                          ? formatDuration(session.targetDurationSec)
                          : '—',
                      valueColor: t.text,
                    ),
                  ),
                  Expanded(
                    child: _buildMetricItem(
                      t,
                      label: 'TARGET HR',
                      value: _formatHrRange(
                        session.targetHrMin,
                        session.targetHrMax,
                      ),
                      valueColor: t.hr,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _buildMetricItem(
                      t,
                      label: 'TARGET LOAD',
                      value: session.targetLoad != null
                          ? session.targetLoad!.toStringAsFixed(2)
                          : '—',
                      valueColor: t.fatigue,
                    ),
                  ),
                  Expanded(
                    child: _buildMetricItem(
                      t,
                      label: 'PERALATAN',
                      value: equipmentSummary,
                      valueColor: t.accent,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
              if (totalSets > 0 || focusAreas.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: t.surface2,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: t.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (totalSets > 0)
                        Text(
                          '${coreSegments.length} gerakan inti · $totalSets set',
                          style: AppTheme.tabularNums(
                            TextStyle(
                              color: t.text,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      if (focusAreas.isNotEmpty) ...[
                        if (totalSets > 0) const SizedBox(height: 2),
                        Text(
                          'Fokus: ${focusAreas.join(' · ')}',
                          style: TextStyle(
                            color: t.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _buildMetricItem(
                    t,
                    label: 'TARGET JARAK',
                    value: session.targetDistanceM != null
                        ? formatDistanceKm(session.targetDistanceM, decimals: 1)
                        : '—',
                    valueColor: t.text,
                  ),
                ),
                Expanded(
                  child: _buildMetricItem(
                    t,
                    label: 'ESTIMASI DURASI',
                    value: session.targetDurationSec != null
                        ? formatDuration(session.targetDurationSec)
                        : '—',
                    valueColor: t.text,
                  ),
                ),
                Expanded(
                  child: _buildMetricItem(
                    t,
                    label: 'TARGET LOAD',
                    value: session.targetLoad != null
                        ? session.targetLoad!.toStringAsFixed(2)
                        : '—',
                    valueColor: t.fatigue,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _buildMetricItem(
                    t,
                    label: 'TARGET PACE UTAMA',
                    value: _formatPaceRange(
                      session.targetPaceMinSec,
                      session.targetPaceMaxSec,
                    ),
                    valueColor: t.pace,
                  ),
                ),
                Expanded(
                  child: _buildMetricItem(
                    t,
                    label: 'TARGET HR PENDAMPING',
                    value: _formatHrRange(
                      session.targetHrMin,
                      session.targetHrMax,
                    ),
                    valueColor: t.hr,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricItem(
    AppColorTokens t, {
    required String label,
    required String value,
    required Color valueColor,
    double fontSize = 15.5,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: t.muted,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: AppTheme.tabularNums(
            TextStyle(
              color: valueColor,
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  String _strengthSectionGroup(String? category) {
    if (category == 'warmup') return 'PEMANASAN';
    if (category == 'cooldown') return 'PENDINGINAN';
    return 'GERAKAN INTI';
  }

  Widget _buildSegmentsCard(AppColorTokens t, PlannedSessionModel session) {
    final isStrength = session.sessionType == 'strength';
    String? lastGroup;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  isStrength ? 'MENU WORKOUT' : 'STRUKTUR SEGMEN',
                  style: TextStyle(
                    color: t.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const Spacer(),
                if (isStrength)
                  _buildSegmentBadge(
                    label:
                        '${_checkedSegmentIndices.length}/${session.segments.length} selesai',
                    color: _checkedSegmentIndices.length ==
                            session.segments.length
                        ? t.accent
                        : t.muted,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            for (var idx = 0; idx < session.segments.length; idx++) ...[
              () {
                final seg = session.segments[idx];
                final isWorkoutSegment = isStrength ||
                    seg.sets != null ||
                    seg.reps != null ||
                    seg.description != null;

                if (!isWorkoutSegment) {
                  final details = <String>[
                    if (seg.distanceM != null)
                      formatDistanceKm(seg.distanceM, decimals: 1),
                    if (seg.durationSec != null) formatDuration(seg.durationSec),
                    if (seg.targetPaceMinSec != null ||
                        seg.targetPaceMaxSec != null)
                      _formatPaceRange(
                        seg.targetPaceMinSec,
                        seg.targetPaceMaxSec,
                      ),
                  ];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: t.surface2,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: t.line),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildStepNumberBadge(t, idx + 1),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    seg.label,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  if (seg.zone != null &&
                                      seg.zone!.trim().isNotEmpty)
                                    _buildSegmentBadge(
                                      label: seg.zone!.toUpperCase(),
                                      color: t.pace,
                                    ),
                                ],
                              ),
                              if (details.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  details.join(' · '),
                                  style: AppTheme.tabularNums(
                                    TextStyle(
                                      color: t.muted,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final group = _strengthSectionGroup(seg.category);
                final showGroupHeader = isStrength && group != lastGroup;
                lastGroup = group;

                final isChecked = _checkedSegmentIndices.contains(idx);
                final setsReps = seg.sets != null && seg.reps != null
                    ? '${seg.sets}×${seg.reps}'
                    : seg.sets != null
                        ? '${seg.sets} set'
                        : seg.reps;
                final categoryLabel = seg.categoryLabel;
                final equipmentLabel = seg.equipmentLabel;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showGroupHeader) ...[
                      if (idx > 0) const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          group,
                          style: TextStyle(
                            color: t.muted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                    ],
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          setState(() {
                            if (isChecked) {
                              _checkedSegmentIndices.remove(idx);
                            } else {
                              _checkedSegmentIndices.add(idx);
                            }
                          });
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isChecked
                                ? t.accent.withValues(alpha: 0.08)
                                : t.surface2,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isChecked
                                  ? t.accent.withValues(alpha: 0.45)
                                  : t.line,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 1),
                                child: isChecked
                                    ? Icon(
                                        Icons.check_circle_rounded,
                                        size: 20,
                                        color: t.accent,
                                      )
                                    : _buildStepNumberBadge(t, idx + 1),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          seg.label,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                            color: isChecked ? t.muted : t.text,
                                            decoration: isChecked
                                                ? TextDecoration.lineThrough
                                                : null,
                                          ),
                                        ),
                                        if (categoryLabel != null &&
                                            categoryLabel.isNotEmpty)
                                          _buildSegmentBadge(
                                            label: categoryLabel,
                                            color: t.fatigue,
                                          ),
                                        if (equipmentLabel != null &&
                                            equipmentLabel.isNotEmpty)
                                          _buildSegmentBadge(
                                            label: equipmentLabel,
                                            color: seg.equipment == 'dumbbell'
                                                ? t.accent
                                                : t.muted,
                                          ),
                                        if (seg.zone != null &&
                                            seg.zone!.trim().isNotEmpty)
                                          _buildSegmentBadge(
                                            label: seg.zone!.toUpperCase(),
                                            color: t.pace,
                                          ),
                                      ],
                                    ),
                                    if (setsReps != null ||
                                        (seg.restSec != null &&
                                            seg.restSec! > 0) ||
                                        seg.durationSec != null) ...[
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          if (setsReps != null &&
                                              setsReps.isNotEmpty)
                                            _buildWorkoutMetricChip(
                                              t,
                                              setsReps,
                                            ),
                                          if (seg.restSec != null &&
                                              seg.restSec! > 0)
                                            _buildWorkoutMetricChip(
                                              t,
                                              'Istirahat ${seg.restSec} dtk',
                                            ),
                                          if (seg.durationSec != null)
                                            _buildWorkoutMetricChip(
                                              t,
                                              formatDuration(seg.durationSec),
                                            ),
                                        ],
                                      ),
                                    ],
                                    if (seg.description != null &&
                                        seg.description!.trim().isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        seg.description!,
                                        style: TextStyle(
                                          color: t.muted,
                                          fontSize: 12.5,
                                          height: 1.45,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              }(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStepNumberBadge(AppColorTokens t, int number) {
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: t.line,
        shape: BoxShape.circle,
      ),
      child: Text(
        '$number',
        style: AppTheme.tabularNums(
          TextStyle(
            color: t.text,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  Widget _buildWorkoutMetricChip(AppColorTokens t, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: t.line),
      ),
      child: Text(
        label,
        style: AppTheme.tabularNums(
          TextStyle(
            color: t.text,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _buildSegmentBadge({
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildApparelCard(
    AppColorTokens t,
    List<ApparelSuggestion> suggestions,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SARAN PAKAIAN DARI GEAR',
              style: TextStyle(
                color: t.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: suggestions
                  .map(
                    (g) => Chip(
                      label: Text(
                        g.brand != null ? '${g.brand} ${g.name}' : g.name,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLinkedActivityCard(
    AppColorTokens t,
    PlannedSessionModel session,
    LinkedSessionActivity act,
  ) {
    final isStrength = session.sessionType == 'strength';
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push('/activities/${act.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'AKTIVITAS TERTAUT',
                    style: TextStyle(
                      color: t.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    formatDateShort(act.startedAt),
                    style: AppTheme.tabularNums(
                      TextStyle(
                        color: t.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, size: 18, color: t.muted),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (!isStrength) ...[
                    Expanded(
                      child: _buildMetricItem(
                        t,
                        label: 'JARAK AKTUAL',
                        value: formatDistanceKm(act.distanceM),
                        valueColor: t.text,
                        fontSize: 14.5,
                      ),
                    ),
                    Expanded(
                      child: _buildMetricItem(
                        t,
                        label: 'PACE RATA-RATA',
                        value: formatPace(act.avgPaceSec),
                        valueColor: t.pace,
                        fontSize: 14.5,
                      ),
                    ),
                  ],
                  Expanded(
                    child: _buildMetricItem(
                      t,
                      label: 'DURASI AKTUAL',
                      value: formatDuration(act.movingSec),
                      valueColor: t.text,
                      fontSize: 14.5,
                    ),
                  ),
                  if (act.avgHr != null)
                    Expanded(
                      child: _buildMetricItem(
                        t,
                        label: 'HR RATA-RATA',
                        value: '${act.avgHr} bpm',
                        valueColor: t.hr,
                        fontSize: 14.5,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusActionsCard(AppColorTokens t, PlannedSessionModel session) {
    final isCompleted = session.status == 'completed';
    final isSkipped = session.status == 'skipped';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'STATUS SESI',
              style: TextStyle(
                color: t.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: (_updatingStatus || isCompleted)
                        ? null
                        : () => _updateStatus('completed'),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Tandai Selesai'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: (_updatingStatus || isSkipped)
                        ? null
                        : () => _updateStatus('skipped'),
                    icon: const Icon(Icons.skip_next_rounded, size: 18),
                    label: const Text('Lewati Sesi'),
                  ),
                ),
              ],
            ),
            if (isCompleted || isSkipped) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _updatingStatus
                    ? null
                    : () => _updateStatus('scheduled'),
                child: const Text('Kembalikan ke Terjadwal'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNotesCard(AppColorTokens t) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'CATATAN PRIBADI',
              style: TextStyle(
                color: t.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Tambahkan catatan latihan atau kondisi rute...',
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _savingNotes ? null : _saveNotes,
              child: _savingNotes
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: t.accentInk,
                      ),
                    )
                  : const Text('Simpan Catatan'),
            ),
          ],
        ),
      ),
    );
  }
}

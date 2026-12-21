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
  String? _errorMessage;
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
                      _buildLinkedActivityCard(t, detail.linkedActivity!),
                    ],
                    const SizedBox(height: 12),
                    _buildNotesCard(t),
                  ],
                ),
    );
  }

  Widget _buildHeaderCard(AppColorTokens t, PlannedSessionModel session) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '${formatShortYmdDate(session.scheduledDate).toUpperCase()} · ${session.phaseLabel.toUpperCase()}',
                  style: TextStyle(
                    color: t.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: t.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    session.statusLabel,
                    style: TextStyle(
                      color: t.accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              session.title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              [
                if (session.targetDistanceM != null)
                  formatDistanceKm(session.targetDistanceM, decimals: 1),
                if (session.targetDurationSec != null)
                  formatDuration(session.targetDurationSec),
              ].join(' · '),
              style: AppTheme.tabularNums(
                TextStyle(
                  color: t.muted,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTargetsCard(AppColorTokens t, PlannedSessionModel session) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TARGET PACE UTAMA',
                    style: TextStyle(
                      color: t.muted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _formatPaceRange(
                      session.targetPaceMinSec,
                      session.targetPaceMaxSec,
                    ),
                    style: AppTheme.tabularNums(
                      TextStyle(
                        color: t.pace,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TARGET HR PENDAMPING',
                    style: TextStyle(
                      color: t.muted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _formatHrRange(session.targetHrMin, session.targetHrMax),
                    style: AppTheme.tabularNums(
                      TextStyle(
                        color: t.hr,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentsCard(AppColorTokens t, PlannedSessionModel session) {
    final isStrength = session.sessionType == 'strength';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
            const SizedBox(height: 10),
            ...session.segments.map((seg) {
              final isRunningCompact = seg.sets == null &&
                  seg.reps == null &&
                  seg.description == null;

              if (isRunningCompact) {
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
                  if (seg.zone != null) seg.zone!.toUpperCase(),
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
                    children: [
                      Expanded(
                        child: Text(
                          seg.label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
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
                  ),
                );
              }

              final setsReps = seg.sets != null && seg.reps != null
                  ? '${seg.sets}×${seg.reps}'
                  : seg.sets != null
                      ? '${seg.sets} set'
                      : seg.reps;
              final metaParts = <String>[
                if (setsReps != null && setsReps.isNotEmpty) setsReps,
                if (seg.restSec != null && seg.restSec! > 0)
                  'Istirahat ${seg.restSec} dtk',
                if (seg.durationSec != null) formatDuration(seg.durationSec),
              ];
              final categoryLabel = seg.categoryLabel;
              final equipmentLabel = seg.equipmentLabel;

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.surface2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: t.line),
                ),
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
                        if (categoryLabel != null && categoryLabel.isNotEmpty)
                          _buildSegmentBadge(
                            label: categoryLabel,
                            color: t.fatigue,
                          ),
                        if (equipmentLabel != null && equipmentLabel.isNotEmpty)
                          _buildSegmentBadge(
                            label: equipmentLabel,
                            color: seg.equipment == 'dumbbell'
                                ? t.accent
                                : t.muted,
                          ),
                      ],
                    ),
                    if (metaParts.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        metaParts.join(' · '),
                        style: AppTheme.tabularNums(
                          TextStyle(
                            color: t.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    if (seg.description != null &&
                        seg.description!.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        seg.description!,
                        style: TextStyle(
                          color: t.muted,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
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
    LinkedSessionActivity act,
  ) {
    return Card(
      child: ListTile(
        onTap: () => context.push('/activities/${act.id}'),
        title: const Text(
          'Aktivitas Tertaut',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${formatDateShort(act.startedAt)} · ${formatDistanceKm(act.distanceM)} · ${formatPace(act.avgPaceSec)}',
          style: AppTheme.tabularNums(
            TextStyle(color: t.muted, fontSize: 12.5),
          ),
        ),
        trailing: Icon(Icons.chevron_right, color: t.muted),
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

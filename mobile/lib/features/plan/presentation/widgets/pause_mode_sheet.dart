import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/plan_models.dart';

Future<void> showPauseModeSheet(
  BuildContext context, {
  required PausePeriodModel? activePause,
  required Future<bool> Function({
    required String reason,
    String? plannedEndDate,
  }) onStartPause,
  required Future<bool> Function() onEndPause,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _PauseModeSheetContent(
      activePause: activePause,
      onStartPause: onStartPause,
      onEndPause: onEndPause,
    ),
  );
}

class _PauseModeSheetContent extends StatefulWidget {
  const _PauseModeSheetContent({
    required this.activePause,
    required this.onStartPause,
    required this.onEndPause,
  });

  final PausePeriodModel? activePause;
  final Future<bool> Function({
    required String reason,
    String? plannedEndDate,
  }) onStartPause;
  final Future<bool> Function() onEndPause;

  @override
  State<_PauseModeSheetContent> createState() => _PauseModeSheetContentState();
}

class _PauseModeSheetContentState extends State<_PauseModeSheetContent> {
  String _reason = 'busy';
  DateTime? _plannedEndDate;
  bool _submitting = false;

  static const _reasons = [
    ('injury', 'Cedera', 'Prioritaskan pemulihan tanpa penalti jadwal.'),
    ('sick', 'Sakit', 'Istirahat penuh hingga kondisi kembali bugar.'),
    ('busy', 'Sibuk', 'Bekukan sesi sementara di tengah jadwal padat.'),
  ];

  String _toYmd(DateTime d) {
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }

  Future<void> _pickEndDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _plannedEndDate ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 90)),
    );
    if (picked != null) {
      setState(() => _plannedEndDate = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final active = widget.activePause;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Mode Jeda Program',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              active != null
                  ? 'Program sedang dibekukan agar hari kosong tidak dianggap terlewat.'
                  : 'Bekukan sementara program latihan tanpa penalti auto-shift.',
              style: TextStyle(color: t.muted, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 16),
            if (active != null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: t.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: t.warning.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Alasan: ${active.reasonLabel}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Mulai: ${formatDateShort(active.startedAt)}',
                      style: TextStyle(color: t.muted, fontSize: 12.5),
                    ),
                    if (active.plannedEndDate != null)
                      Text(
                        'Target selesai: ${formatShortYmdDate(active.plannedEndDate!)}',
                        style: TextStyle(color: t.muted, fontSize: 12.5),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _submitting
                    ? null
                    : () async {
                        setState(() => _submitting = true);
                        final ok = await widget.onEndPause();
                        if (!context.mounted) return;
                        setState(() => _submitting = false);
                        if (ok) Navigator.of(context).pop();
                      },
                child: _submitting
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: t.accentInk,
                        ),
                      )
                    : const Text('Akhiri jeda & lanjutkan'),
              ),
            ] else ...[
              ..._reasons.map((item) {
                final (key, label, desc) = item;
                final selected = _reason == key;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(() => _reason = key),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: selected
                            ? t.warning.withValues(alpha: 0.12)
                            : t.surface2,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected ? t.warning : t.line,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            selected
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            color: selected ? t.warning : t.muted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  desc,
                                  style:
                                      TextStyle(color: t.muted, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: 4),
              OutlinedButton.icon(
                onPressed: _pickEndDate,
                icon: const Icon(Icons.event_outlined, size: 18),
                label: Text(
                  _plannedEndDate != null
                      ? 'Perkiraan selesai: ${formatShortYmdDate(_toYmd(_plannedEndDate!))}'
                      : 'Pilih tanggal selesai (opsional)',
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _submitting
                    ? null
                    : () async {
                        setState(() => _submitting = true);
                        final ok = await widget.onStartPause(
                          reason: _reason,
                          plannedEndDate: _plannedEndDate != null
                              ? _toYmd(_plannedEndDate!)
                              : null,
                        );
                        if (!context.mounted) return;
                        setState(() => _submitting = false);
                        if (ok) Navigator.of(context).pop();
                      },
                child: _submitting
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: t.accentInk,
                        ),
                      )
                    : const Text('Aktifkan Mode Jeda'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

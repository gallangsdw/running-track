import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/activity_detail_models.dart';

class ActivityNotesGearCard extends StatelessWidget {
  const ActivityNotesGearCard({
    required this.detail,
    required this.availableGears,
    required this.saving,
    required this.onSave,
    super.key,
  });

  final ActivityDetail detail;
  final List<GearOption> availableGears;
  final bool saving;
  final Future<void> Function(String? notes, List<String> gearIds) onSave;

  static Future<void> openEditor(
    BuildContext context, {
    required ActivityDetail detail,
    required List<GearOption> availableGears,
    required Future<void> Function(String? notes, List<String> gearIds) onSave,
  }) async {
    final notesController = TextEditingController(text: detail.notes ?? '');
    final selectedGearIds = detail.gears.map((g) => g.id).toSet();

    final result =
        await showModalBottomSheet<({String? notes, List<String> gearIds})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        final t = context.tokens;
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Catatan & Sepatu / Gear',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: notesController,
                      maxLines: 4,
                      maxLength: 2000,
                      decoration: const InputDecoration(
                        labelText: 'Catatan Sesi',
                        hintText:
                            'Bagaimana rasa kaki, cuaca, atau rute hari ini?',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Sepatu & Gear yang Dipakai',
                      style: TextStyle(
                        color: t.muted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (availableGears.isEmpty)
                      Text(
                        'Belum ada gear aktif. Tambahkan sepatu di tab Profil nanti.',
                        style: TextStyle(color: t.muted, fontSize: 12.5),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: availableGears.map((gear) {
                          final selected = selectedGearIds.contains(gear.id);
                          return FilterChip(
                            selected: selected,
                            label: Text(
                              gear.brand != null && gear.brand!.isNotEmpty
                                  ? '${gear.brand} ${gear.name}'
                                  : gear.name,
                            ),
                            selectedColor: t.accent.withValues(alpha: 0.2),
                            checkmarkColor: t.accent,
                            onSelected: (val) {
                              setModalState(() {
                                if (val) {
                                  selectedGearIds.add(gear.id);
                                } else {
                                  selectedGearIds.remove(gear.id);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: () {
                        final text = notesController.text.trim();
                        Navigator.of(context).pop((
                          notes: text.isEmpty ? null : text,
                          gearIds: selectedGearIds.toList(),
                        ));
                      },
                      child: const Text('Simpan Perubahan'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    notesController.dispose();
    if (result != null) {
      await onSave(result.notes, result.gearIds);
    }
  }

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
                const Expanded(
                  child: Text(
                    'Catatan & Gear',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton.icon(
                  onPressed: saving
                      ? null
                      : () => openEditor(
                            context,
                            detail: detail,
                            availableGears: availableGears,
                            onSave: onSave,
                          ),
                  icon: saving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(Icons.edit_outlined, size: 16, color: t.accent),
                  label: Text(
                    'Edit',
                    style: TextStyle(
                      color: t.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              (detail.notes != null && detail.notes!.trim().isNotEmpty)
                  ? detail.notes!
                  : 'Belum ada catatan pribadi untuk sesi ini.',
              style: TextStyle(
                color: (detail.notes != null && detail.notes!.trim().isNotEmpty)
                    ? t.text
                    : t.muted,
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            if (detail.gears.isEmpty)
              Text(
                'Belum ada sepatu/gear tertaut.',
                style: TextStyle(color: t.muted, fontSize: 12.5),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: detail.gears.map((gear) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: t.surface2,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: t.line),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          gear.type == 'shoe'
                              ? Icons.directions_run_rounded
                              : Icons.checkroom_rounded,
                          size: 14,
                          color: t.accent,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          gear.name,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          formatDistanceKm(gear.totalDistanceM, decimals: 0),
                          style: AppTheme.tabularNums(
                            TextStyle(color: t.muted, fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../domain/profile_models.dart';
import 'profile_controller.dart';

class GearManagementScreen extends ConsumerStatefulWidget {
  const GearManagementScreen({super.key});

  @override
  ConsumerState<GearManagementScreen> createState() =>
      _GearManagementScreenState();
}

class _GearManagementScreenState extends ConsumerState<GearManagementScreen> {
  String _selectedType = 'shoe';
  bool _includeRetired = false;

  Future<void> _openEditor({GearItem? existing}) async {
    final type = existing?.type ?? _selectedType;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final brandCtrl = TextEditingController(text: existing?.brand ?? '');
    final maxKmCtrl = TextEditingController(
      text: existing?.maxDistanceM != null
          ? (existing!.maxDistanceM! / 1000).round().toString()
          : (type == 'shoe' ? '800' : ''),
    );
    final totalKmCtrl = TextEditingController(
      text: existing != null
          ? (existing.totalDistanceM / 1000).toStringAsFixed(1)
          : '0',
    );
    var isDefault = existing?.isDefault ?? false;
    final tags = Set<String>.from(existing?.sessionTags ?? const []);
    var saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      existing == null
                          ? (type == 'shoe'
                              ? 'Tambah Sepatu Baru'
                              : 'Tambah Pakaian Baru')
                          : 'Edit ${existing.name}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText:
                            type == 'shoe' ? 'Nama Sepatu *' : 'Nama Pakaian *',
                        hintText: type == 'shoe'
                            ? 'ASICS Novablast 4'
                            : 'Singlet Race Ringan',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: brandCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Merek (opsional)',
                        hintText: 'ASICS / Nike / Brooks',
                      ),
                    ),
                    if (type == 'shoe') ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: totalKmCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Odometer Awal (km)',
                                hintText: '0',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: maxKmCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Target Maks (km)',
                                hintText: '800',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Jadikan sepatu default',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        value: isDefault,
                        onChanged: (v) => setSheetState(() => isDefault = v),
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Tag Kategori Sesi',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final item in [
                            ('easy', 'Easy'),
                            ('speed', 'Speed'),
                            ('long', 'Long'),
                          ])
                            FilterChip(
                              label: Text(item.$2),
                              selected: tags.contains(item.$1),
                              onSelected: (selected) {
                                setSheetState(() {
                                  if (selected) {
                                    tags.add(item.$1);
                                  } else {
                                    tags.remove(item.$1);
                                  }
                                });
                              },
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: saving
                          ? null
                          : () async {
                              final name = nameCtrl.text.trim();
                              if (name.isEmpty) return;

                              final payload = <String, dynamic>{
                                if (existing == null) 'type': type,
                                'name': name,
                                'brand': brandCtrl.text.trim().isEmpty
                                    ? null
                                    : brandCtrl.text.trim(),
                              };

                              if (type == 'shoe') {
                                final totalKm = double.tryParse(
                                      totalKmCtrl.text
                                          .trim()
                                          .replaceAll(',', '.'),
                                    ) ??
                                    0;
                                final maxKm = double.tryParse(
                                  maxKmCtrl.text.trim().replaceAll(',', '.'),
                                );
                                payload['totalDistanceM'] =
                                    (totalKm * 1000).round();
                                payload['maxDistanceM'] =
                                    maxKm != null && maxKm > 0
                                        ? (maxKm * 1000).round()
                                        : null;
                                payload['isDefault'] = isDefault;
                              } else {
                                payload['sessionTags'] = tags.toList();
                              }

                              setSheetState(() => saving = true);
                              final notifier =
                                  ref.read(profileControllerProvider.notifier);
                              final ok = existing == null
                                  ? await notifier.createGear(payload)
                                  : await notifier.updateGear(
                                      existing.id,
                                      payload,
                                    );
                              if (!ctx.mounted) return;
                              setSheetState(() => saving = false);
                              if (ok) Navigator.of(ctx).pop();
                            },
                      child: Text(
                        saving ? 'Menyimpan...' : 'Simpan Gear',
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmDelete(GearItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Gear'),
        content: Text('Hapus "${item.name}" secara permanen?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(profileControllerProvider.notifier).deleteGear(item.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final state = ref.watch(profileControllerProvider);
    final items = state.gears.where((g) {
      if (g.type != _selectedType) return false;
      if (!_includeRetired && g.isRetired) return false;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Manajemen Gear',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: t.accent,
        foregroundColor: t.accentInk,
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add_rounded),
        label: Text(_selectedType == 'shoe' ? 'Tambah Sepatu' : 'Tambah Pakaian'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        children: [
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'shoe', label: Text('Sepatu')),
              ButtonSegment(value: 'apparel', label: Text('Pakaian')),
            ],
            selected: {_selectedType},
            onSelectionChanged: (set) =>
                setState(() => _selectedType = set.first),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Tampilkan gear yang diarsipkan',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
            value: _includeRetired,
            onChanged: (v) => setState(() => _includeRetired = v),
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  _selectedType == 'shoe'
                      ? 'Belum ada sepatu tersimpan. Ketuk "Tambah Sepatu" untuk melacak odometer sepatu lari Anda.'
                      : 'Belum ada pakaian tersimpan. Tambahkan tag Easy, Speed, atau Long untuk saran pakaian otomatis.',
                  style: TextStyle(color: t.muted, fontSize: 13.5, height: 1.4),
                ),
              ),
            )
          else
            ...items.map((item) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _GearCard(
                    item: item,
                    onEdit: () => _openEditor(existing: item),
                    onToggleDefault: item.isShoe && !item.isRetired
                        ? () => ref
                            .read(profileControllerProvider.notifier)
                            .updateGear(item.id, {'isDefault': !item.isDefault})
                        : null,
                    onToggleRetire: () => ref
                        .read(profileControllerProvider.notifier)
                        .updateGear(item.id, {'isRetired': !item.isRetired}),
                    onDelete: () => _confirmDelete(item),
                  ),
                )),
        ],
      ),
    );
  }
}

class _GearCard extends StatelessWidget {
  const _GearCard({
    required this.item,
    required this.onEdit,
    required this.onToggleRetire,
    required this.onDelete,
    this.onToggleDefault,
  });

  final GearItem item;
  final VoidCallback onEdit;
  final VoidCallback? onToggleDefault;
  final VoidCallback onToggleRetire;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final progress = item.odometerProgress;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (item.brand != null && item.brand!.isNotEmpty)
                        Text(
                          item.brand!,
                          style: TextStyle(color: t.muted, fontSize: 12.5),
                        ),
                    ],
                  ),
                ),
                if (item.isDefault)
                  _GearBadge(label: 'Default', color: t.accent),
                if (item.isRetired) ...[
                  const SizedBox(width: 6),
                  _GearBadge(label: 'Arsip', color: t.muted),
                ],
                PopupMenuButton<String>(
                  onSelected: (action) {
                    if (action == 'edit') onEdit();
                    if (action == 'default') onToggleDefault?.call();
                    if (action == 'retire') onToggleRetire();
                    if (action == 'delete') onDelete();
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    if (onToggleDefault != null)
                      PopupMenuItem(
                        value: 'default',
                        child: Text(
                          item.isDefault ? 'Hapus Default' : 'Set Default',
                        ),
                      ),
                    PopupMenuItem(
                      value: 'retire',
                      child: Text(item.isRetired ? 'Aktifkan' : 'Arsipkan'),
                    ),
                    const PopupMenuItem(value: 'delete', child: Text('Hapus')),
                  ],
                ),
              ],
            ),
            if (item.isShoe) ...[
              const SizedBox(height: 10),
              Text(
                item.maxDistanceM != null
                    ? '${formatDistanceKm(item.totalDistanceM, decimals: 1)} / ${(item.maxDistanceM! / 1000).round()} km'
                    : '${formatDistanceKm(item.totalDistanceM, decimals: 1)} ditempuh',
                style: AppTheme.tabularNums(
                  TextStyle(
                    color: t.muted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (progress != null) ...[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 5,
                    backgroundColor: t.surface2,
                    color: progress >= 0.9 ? t.warning : t.accent,
                  ),
                ),
              ],
            ] else if (item.sessionTags.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: item.sessionTags
                    .map((tag) => _GearBadge(label: tag.toUpperCase(), color: t.pace))
                    .toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GearBadge extends StatelessWidget {
  const _GearBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
}

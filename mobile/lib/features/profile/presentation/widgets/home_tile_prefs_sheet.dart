import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../domain/profile_models.dart';

Future<void> showHomeTilePrefsSheet(
  BuildContext context, {
  required HomeTilePrefs? currentPrefs,
  required Future<bool> Function(HomeTilePrefs nextPrefs) onSave,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _HomeTilePrefsSheetContent(
      currentPrefs: currentPrefs,
      onSave: onSave,
    ),
  );
}

class _HomeTilePrefsSheetContent extends StatefulWidget {
  const _HomeTilePrefsSheetContent({
    required this.currentPrefs,
    required this.onSave,
  });

  final HomeTilePrefs? currentPrefs;
  final Future<bool> Function(HomeTilePrefs nextPrefs) onSave;

  @override
  State<_HomeTilePrefsSheetContent> createState() =>
      _HomeTilePrefsSheetContentState();
}

class _HomeTilePrefsSheetContentState
    extends State<_HomeTilePrefsSheetContent> {
  late List<String> _order;
  late Set<String> _visible;
  bool _saving = false;

  static const _tileLabels = {
    'recovery_hours': 'Recovery time',
    'readiness': 'Readiness',
    'training_load': 'Training load',
    'sleep_score': 'Sleep score',
  };

  @override
  void initState() {
    super.initState();
    final prefs = widget.currentPrefs ?? const HomeTilePrefs();
    _order = List<String>.from(prefs.order);
    _visible = Set<String>.from(prefs.visibleTiles);
  }

  void _move(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _order.length) return;
    setState(() {
      final item = _order.removeAt(index);
      _order.insert(target, item);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Atur Tile Status Beranda',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Pilih tile yang ditampilkan dan atur urutannya di halaman Beranda.',
              style: TextStyle(color: t.muted, fontSize: 13),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < _order.length; i++) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: t.surface2,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: t.line),
                ),
                child: Row(
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: i > 0 ? () => _move(i, -1) : null,
                      icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed:
                          i < _order.length - 1 ? () => _move(i, 1) : null,
                      icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _tileLabels[_order[i]] ?? _order[i],
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    Switch(
                      value: _visible.contains(_order[i]),
                      onChanged: (enabled) {
                        if (!enabled && _visible.length <= 1) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Minimal 1 tile harus aktif.'),
                            ),
                          );
                          return;
                        }
                        setState(() {
                          if (enabled) {
                            _visible.add(_order[i]);
                          } else {
                            _visible.remove(_order[i]);
                          }
                        });
                      },
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _saving
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      final next = HomeTilePrefs(
                        order: _order,
                        visibleTiles: _order
                            .where((id) => _visible.contains(id))
                            .toList(),
                      );
                      final ok = await widget.onSave(next);
                      if (!context.mounted) return;
                      setState(() => _saving = false);
                      if (ok) Navigator.of(context).pop();
                    },
              child: Text(_saving ? 'Menyimpan...' : 'Simpan Preferensi Tile'),
            ),
          ],
        ),
      ),
    );
  }
}

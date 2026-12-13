import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../activity_detail/domain/activity_detail_models.dart';
import 'profile_controller.dart';

class ZoneSettingsScreen extends ConsumerStatefulWidget {
  const ZoneSettingsScreen({super.key});

  @override
  ConsumerState<ZoneSettingsScreen> createState() => _ZoneSettingsScreenState();
}

class _ZoneSettingsScreenState extends ConsumerState<ZoneSettingsScreen> {
  String _zoneModel = 'hr_zones';
  final _lthrController = TextEditingController(text: '170');
  final _hrMaxController = TextEditingController(text: '190');
  final _paceController = TextEditingController(text: '5:00');
  final _vdotController = TextEditingController(text: '46');
  int _raceDistanceM = 10000;
  final _raceTimeMinController = TextEditingController(text: '50');
  bool _hydrated = false;
  bool _saving = false;
  String? _errorMessage;

  static const _models = [
    (
      'hr_zones',
      'HR Zones (% LTHR)',
      'Default · Berbasis detak jantung ambang (Friel)',
    ),
    ('threshold_pace', '% Threshold Pace', 'Berbasis pace ambang (lanjutan)'),
    ('daniels_vdot', 'Daniels / VDOT', 'Zona otomatis dari skor VDOT'),
    ('event_based', 'Berbasis Event', 'Hitung zona dari target waktu race'),
  ];

  @override
  void dispose() {
    _lthrController.dispose();
    _hrMaxController.dispose();
    _paceController.dispose();
    _vdotController.dispose();
    _raceTimeMinController.dispose();
    super.dispose();
  }

  void _hydrateFromState(ProfileState state) {
    if (_hydrated) return;
    final settings = state.settings;
    if (settings == null) return;
    _hydrated = true;

    _zoneModel = settings.zoneModel;
    if (settings.lthr != null) {
      _lthrController.text = settings.lthr.toString();
    }
    if (settings.hrMax != null) {
      _hrMaxController.text = settings.hrMax.toString();
    }
    if (settings.thresholdPaceSec != null) {
      _paceController.text =
          formatPace(settings.thresholdPaceSec, includeUnit: false);
    }
    if (settings.vdot != null) {
      _vdotController.text = settings.vdot!.toStringAsFixed(1);
    }
    if (settings.targetRaceDistanceM != null) {
      const supported = [5000, 10000, 21097, 42195];
      if (supported.contains(settings.targetRaceDistanceM)) {
        _raceDistanceM = settings.targetRaceDistanceM!;
      }
    }
    if (settings.targetRaceTimeSec != null) {
      _raceTimeMinController.text =
          (settings.targetRaceTimeSec! / 60).round().toString();
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    final payload = <String, dynamic>{'zoneModel': _zoneModel};

    final paceText = _paceController.text.trim();
    final thresholdPaceSec = paceText.isEmpty ? null : parsePaceInput(paceText);
    if (_zoneModel == 'threshold_pace') {
      if (thresholdPaceSec == null) {
        setState(() {
          _errorMessage = 'Format Threshold Pace harus mm:ss (contoh 5:00).';
          _saving = false;
        });
        return;
      }
      payload['thresholdPaceSec'] = thresholdPaceSec;
    } else if (paceText.isNotEmpty) {
      if (thresholdPaceSec == null) {
        setState(() {
          _errorMessage = 'Format Threshold Pace harus mm:ss (contoh 5:00).';
          _saving = false;
        });
        return;
      }
      payload['thresholdPaceSec'] = thresholdPaceSec;
    } else {
      payload['thresholdPaceSec'] = null;
    }

    final lthrText = _lthrController.text.trim();
    final lthr = lthrText.isEmpty ? null : int.tryParse(lthrText);
    if (_zoneModel == 'hr_zones') {
      if (lthr == null || lthr < 90 || lthr > 220) {
        setState(() {
          _errorMessage = 'Masukkan nilai LTHR antara 90–220 bpm.';
          _saving = false;
        });
        return;
      }
      payload['lthr'] = lthr;
    } else if (lthrText.isNotEmpty) {
      if (lthr == null || lthr < 90 || lthr > 220) {
        setState(() {
          _errorMessage = 'Masukkan nilai LTHR antara 90–220 bpm.';
          _saving = false;
        });
        return;
      }
      payload['lthr'] = lthr;
    } else {
      payload['lthr'] = null;
    }

    final hrMaxText = _hrMaxController.text.trim();
    final hrMax = hrMaxText.isEmpty ? null : int.tryParse(hrMaxText);
    if (hrMaxText.isNotEmpty) {
      if (hrMax == null || hrMax < 110 || hrMax > 240) {
        setState(() {
          _errorMessage = 'Masukkan nilai HR Max antara 110–240 bpm.';
          _saving = false;
        });
        return;
      }
      payload['hrMax'] = hrMax;
    } else {
      payload['hrMax'] = null;
    }

    if (_zoneModel == 'daniels_vdot') {
      final vdot = double.tryParse(
        _vdotController.text.trim().replaceAll(',', '.'),
      );
      if (vdot == null || vdot < 20 || vdot > 85) {
        setState(() {
          _errorMessage = 'Masukkan nilai VDOT antara 20–85.';
          _saving = false;
        });
        return;
      }
      payload['vdot'] = vdot;
    }

    if (_zoneModel == 'event_based') {
      final mins = int.tryParse(_raceTimeMinController.text.trim());
      if (mins == null || mins < 5 || mins > 600) {
        setState(() {
          _errorMessage = 'Masukkan perkiraan waktu race dalam menit (5–600).';
          _saving = false;
        });
        return;
      }
      payload['targetRaceDistanceM'] = _raceDistanceM;
      payload['targetRaceTimeSec'] = mins * 60;
    }

    final ok =
        await ref.read(profileControllerProvider.notifier).updateSettings(payload);
    if (!mounted) return;
    setState(() => _saving = false);

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pengaturan zona disimpan. Kalkulasi ulang berjalan di latar belakang.',
          ),
        ),
      );
      context.pop();
    } else {
      final err = ref.read(profileControllerProvider).errorMessage;
      setState(() => _errorMessage = err ?? 'Gagal menyimpan pengaturan zona.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final state = ref.watch(profileControllerProvider);
    _hydrateFromState(state);

    final boundaries = state.resolvedZones;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Pengaturan Zona & Ambang',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (_errorMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: t.hr.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: t.hr.withValues(alpha: 0.45)),
              ),
              child: Text(
                _errorMessage!,
                style: TextStyle(color: t.hr, fontSize: 13),
              ),
            ),
            const SizedBox(height: 12),
          ],

          // BLOK 1 — Ambang Dasar Pelari (selalu tampil, independen dari model aktif)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'BLOK 1 · AMBANG DASAR PELARI',
                    style: TextStyle(
                      color: t.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Selalu aktif untuk kalkulasi beban rTSS, saran pace harian, target Plan, dan fallback jika data HR tidak memadai.',
                    style: TextStyle(color: t.muted, fontSize: 12.5, height: 1.35),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _lthrController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: _zoneModel == 'hr_zones'
                                ? 'LTHR (bpm) *'
                                : 'LTHR (bpm)',
                            hintText: '170',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _hrMaxController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'HR Max (bpm)',
                            hintText: '190',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _paceController,
                    keyboardType: TextInputType.datetime,
                    decoration: InputDecoration(
                      labelText: _zoneModel == 'threshold_pace'
                          ? 'Threshold Pace (mm:ss /km) *'
                          : 'Threshold Pace (mm:ss /km)',
                      hintText: '5:00',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // BLOK 2 — Model Penentu Zona Aktif
          Text(
            'BLOK 2 · MODEL PENENTU ZONA AKTIF',
            style: TextStyle(
              color: t.muted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 10),
          ..._models.map((item) {
            final (id, title, subtitle) = item;
            final selected = _zoneModel == id;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => setState(() => _zoneModel = id),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: selected
                        ? t.accent.withValues(alpha: 0.12)
                        : t.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: selected ? t.accent : t.line,
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        selected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        color: selected ? t.accent : t.muted,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: TextStyle(color: t.muted, fontSize: 12.5),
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

          if (_zoneModel == 'daniels_vdot' || _zoneModel == 'event_based') ...[
            const SizedBox(height: 4),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Parameter Tambahan Model',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    if (_zoneModel == 'daniels_vdot')
                      TextField(
                        controller: _vdotController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Nilai VDOT (20–85)',
                          hintText: '46',
                        ),
                      ),
                    if (_zoneModel == 'event_based') ...[
                      DropdownButtonFormField<int>(
                        initialValue: _raceDistanceM,
                        decoration:
                            const InputDecoration(labelText: 'Jarak Race'),
                        items: const [
                          DropdownMenuItem(
                            value: 5000,
                            child: Text('5K (5 km)'),
                          ),
                          DropdownMenuItem(
                            value: 10000,
                            child: Text('10K (10 km)'),
                          ),
                          DropdownMenuItem(
                            value: 21097,
                            child: Text('Half Marathon (21,1 km)'),
                          ),
                          DropdownMenuItem(
                            value: 42195,
                            child: Text('Full Marathon (42,2 km)'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _raceDistanceM = v);
                        },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _raceTimeMinController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Target Waktu Race (menit)',
                          hintText: '50',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],

          if (boundaries != null) ...[
            const SizedBox(height: 12),
            _ResolvedZonesPreviewCard(boundaries: boundaries),
          ],

          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: t.accentInk,
                    ),
                  )
                : const Text('Simpan & Hitung Ulang Zona'),
          ),
        ],
      ),
    );
  }
}

class _ResolvedZonesPreviewCard extends StatelessWidget {
  const _ResolvedZonesPreviewCard({required this.boundaries});

  final ZoneBoundaries boundaries;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final showHr = boundaries.model == 'hr_zones';
    final zoneEntries = showHr && boundaries.hasSevenHrZones
        ? const [
            ('z1', 'Z1', 1),
            ('z2', 'Z2', 2),
            ('z3', 'Z3', 3),
            ('z4', 'Z4', 4),
            ('z5a', 'Z5a', 5),
            ('z5b', 'Z5b', 5),
            ('z5c', 'Z5c', 5),
          ]
        : const [
            ('z1', 'Z1', 1),
            ('z2', 'Z2', 2),
            ('z3', 'Z3', 3),
            ('z4', 'Z4', 4),
            ('z5', 'Z5', 5),
          ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'BATAS ZONA AKTIF SAAT INI',
              style: TextStyle(
                color: t.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < zoneEntries.length; i++) ...[
              _buildRow(
                t,
                key: zoneEntries[i].$1,
                label: zoneEntries[i].$2,
                zoneNumber: zoneEntries[i].$3,
                showHr: showHr,
              ),
              if (i < zoneEntries.length - 1) const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }

  Color _dotColor(AppColorTokens t, String key, int zoneNumber) {
    switch (key) {
      case 'z5a':
        return t.z5.withValues(alpha: 0.65);
      case 'z5b':
        return t.z5.withValues(alpha: 0.85);
      case 'z5c':
        return t.z5;
      default:
        return t.zoneColor(zoneNumber);
    }
  }

  Widget _buildRow(
    AppColorTokens t, {
    required String key,
    required String label,
    required int zoneNumber,
    required bool showHr,
  }) {
    String rangeText = '—';
    if (showHr) {
      final hr = boundaries.hrZoneFor(key);
      if (hr != null) {
        if (hr.minHr <= 0 && hr.maxHr != null) {
          rangeText = '≤ ${hr.maxHr} bpm';
        } else if (hr.maxHr == null && hr.minHr > 0) {
          rangeText = '≥ ${hr.minHr} bpm';
        } else if (hr.maxHr != null) {
          rangeText = '${hr.minHr}–${hr.maxHr} bpm';
        }
      }
    } else {
      final pace = boundaries.paceZoneFor(key);
      if (pace != null) {
        final minP = pace.minPaceSecPerKm;
        final maxP = pace.maxPaceSecPerKm;
        if (minP != null && maxP == null) {
          rangeText = '≥ ${formatPace(minP, includeUnit: false)} /km';
        } else if (minP == null && maxP != null) {
          rangeText = '≤ ${formatPace(maxP, includeUnit: false)} /km';
        } else if (minP != null && maxP != null) {
          rangeText =
              '${formatPace(minP, includeUnit: false)}–${formatPace(maxP, includeUnit: false)} /km';
        }
      }
    }

    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: _dotColor(t, key, zoneNumber),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        ),
        const Spacer(),
        Text(
          rangeText,
          style: AppTheme.tabularNums(
            TextStyle(
              color: t.muted,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

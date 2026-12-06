import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/onboarding_repository.dart';

class ZoneWizardScreen extends ConsumerStatefulWidget {
  const ZoneWizardScreen({super.key});

  @override
  ConsumerState<ZoneWizardScreen> createState() => _ZoneWizardScreenState();
}

class _ZoneWizardScreenState extends ConsumerState<ZoneWizardScreen> {
  String _zoneModel = 'hr_zones';
  final _paceController = TextEditingController(text: '5:00');
  final _lthrController = TextEditingController(text: '170');
  final _hrMaxController = TextEditingController(text: '190');
  final _vdotController = TextEditingController(text: '46');
  int _raceDistanceM = 10000;
  final _raceTimeMinController = TextEditingController(text: '50');
  bool _saving = false;
  String? _errorMessage;

  static const _models = [
    (
      'hr_zones',
      'HR Zones (% LTHR)',
      'Disarankan · Berbasis detak jantung ambang (Friel)',
    ),
    ('threshold_pace', '% Threshold Pace', 'Berbasis pace ambang (lanjutan)'),
    ('daniels_vdot', 'Daniels / VDOT', 'Zona otomatis dari skor VDOT'),
    ('event_based', 'Berbasis Event', 'Hitung zona dari target waktu race'),
  ];

  @override
  void dispose() {
    _paceController.dispose();
    _lthrController.dispose();
    _hrMaxController.dispose();
    _vdotController.dispose();
    _raceTimeMinController.dispose();
    super.dispose();
  }

  Future<void> _saveAndContinue() async {
    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      final payload = <String, dynamic>{'zoneModel': _zoneModel};

      final paceText = _paceController.text.trim();
      final thresholdPaceSec =
          paceText.isEmpty ? null : parsePaceInput(paceText);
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
      }

      if (_zoneModel == 'daniels_vdot') {
        final vdot = double.tryParse(_vdotController.text.trim());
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
            _errorMessage = 'Masukkan perkiraan waktu race dalam menit.';
            _saving = false;
          });
          return;
        }
        payload['targetRaceDistanceM'] = _raceDistanceM;
        payload['targetRaceTimeSec'] = mins * 60;
      }

      await ref.read(onboardingRepositoryProvider).saveZoneSettings(payload);
      await ref.read(authControllerProvider.notifier).completeOnboarding();
      if (mounted) {
        context.go('/home');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = extractApiErrorMessage(error));
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _skip() async {
    await ref.read(authControllerProvider.notifier).completeOnboarding();
    if (mounted) {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Wizard Zona Latihan',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            'Langkah 2 dari 2 · Kalibrasi Zona Z1–Z5',
            style: TextStyle(
              color: t.muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Zona digunakan oleh Impact Engine untuk menilai tingkat beban setiap sesi lari Anda.',
            style: TextStyle(color: t.muted, fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 16),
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
          const SizedBox(height: 8),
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
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ambang Dasar Pelari',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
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
                      helperText:
                          'Wajib untuk model % Threshold Pace; opsional untuk model lain (dipakai hitung beban rTSS, saran pace, & fallback jika HR kosong).',
                      helperMaxLines: 3,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_zoneModel == 'daniels_vdot' || _zoneModel == 'event_based') ...[
            const SizedBox(height: 12),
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
                          DropdownMenuItem(value: 5000, child: Text('5K (5 km)')),
                          DropdownMenuItem(
                              value: 10000, child: Text('10K (10 km)')),
                          DropdownMenuItem(
                              value: 21097,
                              child: Text('Half Marathon (21,1 km)')),
                          DropdownMenuItem(
                              value: 42195,
                              child: Text('Full Marathon (42,2 km)')),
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
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _saveAndContinue,
            child: _saving
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: t.accentInk,
                    ),
                  )
                : const Text('Simpan & Masuk Beranda'),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: _saving ? null : _skip,
            child: Text(
              'Lewati & pakai default',
              style: TextStyle(color: t.muted, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

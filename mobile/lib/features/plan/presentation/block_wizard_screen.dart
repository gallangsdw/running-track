import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../home/presentation/home_controller.dart';
import '../data/plan_repository.dart';
import '../domain/plan_models.dart';
import 'plan_controller.dart';

class BlockWizardScreen extends ConsumerStatefulWidget {
  const BlockWizardScreen({super.key});

  @override
  ConsumerState<BlockWizardScreen> createState() => _BlockWizardScreenState();
}

class _BlockWizardScreenState extends ConsumerState<BlockWizardScreen> {
  int _step = 0;

  // Step 1: Target Event
  final _eventNameController = TextEditingController();
  int _distancePresetM = 21097;
  bool _isCustomDistance = false;
  final _customDistanceKmController = TextEditingController(text: '15');
  DateTime _eventDate = DateTime.now().add(const Duration(days: 84));
  final _targetHoursController = TextEditingController();
  final _targetMinsController = TextEditingController();

  // Step 2: Ketersediaan
  int _trainingDaysPerWeek = 4;
  int _longRunDayOfWeek = 0; // 0 = Minggu
  final _initialVolumeKmController = TextEditingController();

  // Step 3: Metodologi
  String _methodology = 'threshold';
  bool _confirmRisk = false;

  // Step 4: Preview & Save
  BlockPreviewData? _preview;
  bool _loadingPreview = false;
  bool _saving = false;
  String? _errorMessage;

  static const _distancePresets = [
    (5000, '5K'),
    (10000, '10K'),
    (21097, 'HM'),
    (42195, 'FM'),
  ];

  static const _dayLabels = [
    (0, 'Min'),
    (1, 'Sen'),
    (2, 'Sel'),
    (3, 'Rab'),
    (4, 'Kam'),
    (5, 'Jum'),
    (6, 'Sab'),
  ];

  static const _methodologies = [
    (
      'threshold',
      'Threshold',
      'Disarankan · ~75% Easy, ~20% Threshold, ~5% kecepatan.',
      true,
    ),
    (
      'polarized',
      'Polarized 80/20',
      '~80% sangat santai (Z1–Z2), ~20% intensitas tinggi (Z4–Z5).',
      false,
    ),
    (
      'pyramidal',
      'Pyramidal',
      'Transisi bertahap Z1–Z2, Z3 tempo, dan Z4–Z5; ideal untuk HM/FM.',
      false,
    ),
    (
      'norwegian',
      'Norwegian',
      'Volume tinggi + porsi threshold terkontrol (~25% Z4). Memerlukan fondasi kuat.',
      false,
    ),
    (
      'daniels',
      'Daniels / VDOT',
      'Distribusi fase E/M/T/I/R dengan target pace presisi dari VDOT.',
      false,
    ),
    (
      'base',
      'Base-building',
      '~90% lari aerobik santai + strides ringan untuk fondasi daya tahan.',
      false,
    ),
  ];

  @override
  void dispose() {
    _eventNameController.dispose();
    _customDistanceKmController.dispose();
    _targetHoursController.dispose();
    _targetMinsController.dispose();
    _initialVolumeKmController.dispose();
    super.dispose();
  }

  String _toYmd(DateTime d) {
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }

  int? _resolveDistanceM() {
    if (!_isCustomDistance) return _distancePresetM;
    final km = double.tryParse(
      _customDistanceKmController.text.trim().replaceAll(',', '.'),
    );
    if (km == null || km < 1 || km > 200) return null;
    return (km * 1000).round();
  }

  int? _resolveTargetTimeSec() {
    final hText = _targetHoursController.text.trim();
    final mText = _targetMinsController.text.trim();
    if (hText.isEmpty && mText.isEmpty) return null;
    final h = hText.isEmpty ? 0 : int.tryParse(hText);
    final m = mText.isEmpty ? 0 : int.tryParse(mText);
    if (h == null || m == null || h < 0 || m < 0 || m >= 60) return -1;
    final total = h * 3600 + m * 60;
    return total > 0 ? total : null;
  }

  Map<String, dynamic>? _buildPayload({bool includeConfirmRisk = false}) {
    final eventName = _eventNameController.text.trim();
    if (eventName.isEmpty) {
      setState(() => _errorMessage = 'Masukkan nama target event Anda.');
      return null;
    }

    final distanceM = _resolveDistanceM();
    if (distanceM == null) {
      setState(() => _errorMessage = 'Jarak custom harus antara 1–200 km.');
      return null;
    }

    final targetTimeSec = _resolveTargetTimeSec();
    if (targetTimeSec == -1) {
      setState(
        () => _errorMessage = 'Format target waktu tidak valid (menit 0–59).',
      );
      return null;
    }

    double? initialVol;
    final volText = _initialVolumeKmController.text.trim().replaceAll(',', '.');
    if (volText.isNotEmpty) {
      initialVol = double.tryParse(volText);
      if (initialVol == null || initialVol < 5 || initialVol > 300) {
        setState(
          () => _errorMessage = 'Volume mingguan awal harus antara 5–300 km.',
        );
        return null;
      }
    }

    return <String, dynamic>{
      'eventName': eventName,
      'eventDistanceM': distanceM,
      'eventDate': _toYmd(_eventDate),
      'targetTimeSec': ?targetTimeSec,
      'methodology': _methodology,
      'trainingDaysPerWeek': _trainingDaysPerWeek,
      'longRunDayOfWeek': _longRunDayOfWeek,
      'initialWeeklyVolumeKm': ?initialVol,
      if (includeConfirmRisk && _confirmRisk) 'confirmRisk': true,
    };
  }

  Future<void> _pickEventDate() async {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final picked = await showDatePicker(
      context: context,
      initialDate: _eventDate.isAfter(tomorrow) ? _eventDate : tomorrow,
      firstDate: tomorrow,
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
    );
    if (picked != null) {
      setState(() => _eventDate = picked);
    }
  }

  void _nextFromStep1() {
    setState(() => _errorMessage = null);
    if (_eventNameController.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Masukkan nama event (mis. Jakarta HM).');
      return;
    }
    if (_resolveDistanceM() == null) {
      setState(() => _errorMessage = 'Jarak custom harus antara 1–200 km.');
      return;
    }
    if (_resolveTargetTimeSec() == -1) {
      setState(
        () => _errorMessage = 'Format target waktu tidak valid (menit 0–59).',
      );
      return;
    }
    setState(() => _step = 1);
  }

  void _nextFromStep2() {
    setState(() => _errorMessage = null);
    final volText = _initialVolumeKmController.text.trim().replaceAll(',', '.');
    if (volText.isNotEmpty) {
      final vol = double.tryParse(volText);
      if (vol == null || vol < 5 || vol > 300) {
        setState(
          () => _errorMessage = 'Volume mingguan awal harus antara 5–300 km.',
        );
        return;
      }
    }
    setState(() => _step = 2);
  }

  Future<void> _loadPreviewAndAdvance() async {
    setState(() => _errorMessage = null);
    final payload = _buildPayload();
    if (payload == null) return;

    setState(() {
      _loadingPreview = true;
      _confirmRisk = false;
    });

    try {
      final preview = await ref.read(planRepositoryProvider).previewBlock(payload);
      if (!mounted) return;

      if (preview.requiresRiskConfirmation) {
        setState(() => _loadingPreview = false);
        final confirmed = await _showNorwegianRiskDialog(preview.riskWarnings);
        if (!mounted || !confirmed) return;
        setState(() {
          _confirmRisk = true;
          _preview = preview;
          _step = 3;
        });
        return;
      }

      setState(() {
        _loadingPreview = false;
        _preview = preview;
        _step = 3;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingPreview = false;
        _errorMessage = extractApiErrorMessage(error);
      });
    }
  }

  Future<bool> _showNorwegianRiskDialog(List<String> warnings) async {
    final t = context.tokens;
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: t.warning),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Peringatan Risiko Norwegian',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Volume mingguan atau kebugaran (CTL) saat ini masih di bawah ambang aman untuk metodologi Norwegian.',
              style: TextStyle(fontSize: 13.5, height: 1.4),
            ),
            if (warnings.isNotEmpty) ...[
              const SizedBox(height: 10),
              ...warnings.map(
                (w) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('• ', style: TextStyle(color: t.warning)),
                      Expanded(
                        child: Text(
                          w,
                          style: TextStyle(
                            color: t.muted,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Pilih metodologi lain'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Saya paham risikonya, lanjutkan'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _saveBlock() async {
    final payload = _buildPayload(includeConfirmRisk: true);
    if (payload == null) return;

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      await ref.read(planRepositoryProvider).createBlock(payload);
      await Future.wait([
        ref.read(planControllerProvider.notifier).refresh(),
        ref
            .read(homeControllerProvider.notifier)
            .refresh(triggerSync: false),
      ]);
      if (!mounted) return;
      context.pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMessage = extractApiErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Buat Program Latihan',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= _step ? t.accent : t.line,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                if (i < 3) const SizedBox(width: 6),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Langkah ${_step + 1} dari 4 · ${_stepTitle(_step)}',
            style: TextStyle(
              color: t.muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 14),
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
          if (_step == 0) _buildStep1(t),
          if (_step == 1) _buildStep2(t),
          if (_step == 2) _buildStep3(t),
          if (_step == 3) _buildStep4(t),
        ],
      ),
    );
  }

  String _stepTitle(int step) {
    switch (step) {
      case 0:
        return 'Target Event';
      case 1:
        return 'Ketersediaan & Volume Awal';
      case 2:
        return 'Pilihan Metodologi';
      default:
        return 'Ringkasan Program';
    }
  }

  Widget _buildStep1(AppColorTokens t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _eventNameController,
                  decoration: const InputDecoration(
                    labelText: 'Nama Event / Lomba *',
                    hintText: 'Mis. Jakarta Half Marathon',
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Jarak Race',
                  style: TextStyle(
                    color: t.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ..._distancePresets.map((preset) {
                      final (meters, label) = preset;
                      final selected =
                          !_isCustomDistance && _distancePresetM == meters;
                      return ChoiceChip(
                        label: Text(label),
                        selected: selected,
                        onSelected: (_) {
                          setState(() {
                            _isCustomDistance = false;
                            _distancePresetM = meters;
                          });
                        },
                      );
                    }),
                    ChoiceChip(
                      label: const Text('Custom'),
                      selected: _isCustomDistance,
                      onSelected: (_) {
                        setState(() => _isCustomDistance = true);
                      },
                    ),
                  ],
                ),
                if (_isCustomDistance) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _customDistanceKmController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Jarak Custom (km)',
                      hintText: '15',
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  'Tanggal Race',
                  style: TextStyle(
                    color: t.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: _pickEventDate,
                  icon: const Icon(Icons.calendar_today_rounded, size: 18),
                  label: Text(formatShortYmdDate(_toYmd(_eventDate))),
                ),
                const SizedBox(height: 14),
                Text(
                  'Target Waktu (Opsional)',
                  style: TextStyle(
                    color: t.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _targetHoursController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Jam',
                          hintText: '1',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _targetMinsController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Menit',
                          hintText: '50',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _nextFromStep1,
          child: const Text('Lanjut: Ketersediaan'),
        ),
      ],
    );
  }

  Widget _buildStep2(AppColorTokens t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hari Latihan per Minggu: $_trainingDaysPerWeek hari',
                  style: AppTheme.tabularNums(
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (var d = 3; d <= 7; d++)
                      ChoiceChip(
                        label: Text('${d}x'),
                        selected: _trainingDaysPerWeek == d,
                        onSelected: (_) =>
                            setState(() => _trainingDaysPerWeek = d),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'Hari Long Run',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _dayLabels.map((item) {
                    final (dayIdx, label) = item;
                    return ChoiceChip(
                      label: Text(label),
                      selected: _longRunDayOfWeek == dayIdx,
                      onSelected: (_) =>
                          setState(() => _longRunDayOfWeek = dayIdx),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _initialVolumeKmController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Volume Mingguan Awal (km, opsional)',
                    hintText: 'Otomatis dari riwayat 4 minggu terakhir',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _step = 0),
                child: const Text('Kembali'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: _nextFromStep2,
                child: const Text('Lanjut: Metodologi'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStep3(AppColorTokens t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._methodologies.map((item) {
          final (id, title, subtitle, isRecommended) = item;
          final selected = _methodology == id;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => setState(() {
                _methodology = id;
                _confirmRisk = false;
              }),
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
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                          Row(
                            children: [
                              Text(
                                title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                ),
                              ),
                              if (isRecommended) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: t.accent.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    'Default',
                                    style: TextStyle(
                                      color: t.accent,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            subtitle,
                            style: TextStyle(
                              color: t.muted,
                              fontSize: 12.5,
                              height: 1.35,
                            ),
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
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _loadingPreview
                    ? null
                    : () => setState(() => _step = 1),
                child: const Text('Kembali'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: _loadingPreview ? null : _loadPreviewAndAdvance,
                child: _loadingPreview
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: t.accentInk,
                        ),
                      )
                    : const Text('Lihat Preview'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStep4(AppColorTokens t) {
    final preview = _preview;
    if (preview == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _eventNameController.text.trim(),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${formatDistanceKm(_resolveDistanceM(), decimals: 1)} · ${formatShortYmdDate(_toYmd(_eventDate))} · Metodologi ${_methodology.toUpperCase()}',
                  style: TextStyle(color: t.muted, fontSize: 12.5),
                ),
                const SizedBox(height: 12),
                Text(
                  'STRUKTUR FASE',
                  style: TextStyle(
                    color: t.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: preview.phases
                      .map(
                        (p) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: t.surface2,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: t.line),
                          ),
                          child: Text(
                            '${p.label} · ${p.weeks} mgg',
                            style: AppTheme.tabularNums(
                              const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PREVIEW MINGGU PERTAMA',
                  style: TextStyle(
                    color: t.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 10),
                ...preview.firstWeekPreview.map((s) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 82,
                          child: Text(
                            formatShortYmdDate(s.scheduledDate),
                            style: TextStyle(
                              color: t.muted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            s.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        if (s.targetDistanceM != null)
                          Text(
                            formatDistanceKm(s.targetDistanceM, decimals: 1),
                            style: AppTheme.tabularNums(
                              TextStyle(
                                color: t.pace,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _saving ? null : () => setState(() => _step = 2),
                child: const Text('Kembali'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: _saving ? null : _saveBlock,
                child: _saving
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: t.accentInk,
                        ),
                      )
                    : const Text('Simpan & Aktifkan Program'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

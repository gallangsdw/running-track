import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/onboarding_repository.dart';

class IntervalsConnectScreen extends ConsumerStatefulWidget {
  const IntervalsConnectScreen({super.key});

  @override
  ConsumerState<IntervalsConnectScreen> createState() =>
      _IntervalsConnectScreenState();
}

class _IntervalsConnectScreenState
    extends ConsumerState<IntervalsConnectScreen> {
  final _formKey = GlobalKey<FormState>();
  final _athleteIdController = TextEditingController();
  final _apiKeyController = TextEditingController();

  bool _obscureApiKey = true;
  bool _connecting = false;
  bool _importingFiles = false;
  String? _errorMessage;
  IntervalsConnectResult? _connectedResult;
  SyncJobStatus? _syncJobStatus;
  FileImportResult? _fileImportResult;
  Timer? _pollTimer;

  @override
  void dispose() {
    _pollTimer?.cancel();
    _athleteIdController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _connecting = true;
      _errorMessage = null;
    });

    try {
      final repo = ref.read(onboardingRepositoryProvider);
      final result = await repo.connectIntervals(
        athleteId: _athleteIdController.text,
        apiKey: _apiKeyController.text,
      );
      await ref.read(authControllerProvider.notifier).markIntervalsConnected();
      if (!mounted) return;
      setState(() {
        _connectedResult = result;
        _syncJobStatus = SyncJobStatus(
          id: result.initialSyncJobId,
          status: 'queued',
          totalItems: 0,
          processedItems: 0,
        );
      });
      _startPollingJob(result.initialSyncJobId);
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = extractApiErrorMessage(error));
    } finally {
      if (mounted) {
        setState(() => _connecting = false);
      }
    }
  }

  void _startPollingJob(String jobId) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        final status =
            await ref.read(onboardingRepositoryProvider).getSyncJob(jobId);
        if (!mounted) return;
        setState(() => _syncJobStatus = status);
        if (status.isTerminal) {
          _pollTimer?.cancel();
        }
      } catch (_) {
        // Biarkan poll berikutnya mencoba lagi tanpa memblokir pengguna.
      }
    });
  }

  Future<void> _pickAndUploadFiles() async {
    setState(() {
      _importingFiles = true;
      _errorMessage = null;
    });

    try {
      final picked = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: const ['fit', 'tcx', 'gpx', 'zip'],
      );
      if (picked == null || picked.files.isEmpty) {
        return;
      }

      final result = await ref
          .read(onboardingRepositoryProvider)
          .importActivityFiles(picked.files);
      if (!mounted) return;
      setState(() => _fileImportResult = result);
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = extractApiErrorMessage(error));
    } finally {
      if (mounted) {
        setState(() => _importingFiles = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final authState = ref.watch(authControllerProvider);
    final canPop = context.canPop();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Hubungkan Data Lari',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        leading: canPop
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => context.pop(),
              )
            : null,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            'Langkah 1 dari 2 · Sumber Data Huawei Watch Fit 4',
            style: TextStyle(
              color: t.muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Panduan 2 Langkah (Huawei Health → Intervals.icu)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  _GuideStep(
                    number: '1',
                    text:
                        'Di situs Intervals.icu → Settings → Connections, tautkan langsung akun Huawei Health (Health Service Kit).',
                  ),
                  const SizedBox(height: 8),
                  _GuideStep(
                    number: '2',
                    text:
                        'Buka Settings → Developer Settings di Intervals.icu, lalu salin Athlete ID (mis. i123456) dan Personal API Key ke form di bawah.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: t.hr.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: t.hr.withValues(alpha: 0.55), width: 1.4),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, color: t.hr, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Jangan hubungkan via Strava',
                        style: TextStyle(
                          color: t.hr,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Kebijakan API Strava memblokir pengiriman webhook dan akses data aktivitas pihak ketiga. Pastikan koneksi langsung Huawei Health → Intervals.icu.',
                        style: TextStyle(
                          color: t.text,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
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
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Kredensial Intervals.icu',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (authState.intervalsConnected)
                          Chip(
                            label: Text(
                              'Terhubung',
                              style: TextStyle(
                                color: t.accent,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            backgroundColor: t.accent.withValues(alpha: 0.14),
                            side: BorderSide(
                              color: t.accent.withValues(alpha: 0.4),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _athleteIdController,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Athlete ID',
                        hintText: 'i123456',
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Athlete ID wajib diisi';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _apiKeyController,
                      obscureText: _obscureApiKey,
                      decoration: InputDecoration(
                        labelText: 'Personal API Key',
                        suffixIcon: IconButton(
                          onPressed: () =>
                              setState(() => _obscureApiKey = !_obscureApiKey),
                          icon: Icon(
                            _obscureApiKey
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: t.muted,
                          ),
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Personal API Key wajib diisi';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _connecting ? null : _connect,
                      child: _connecting
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: t.accentInk,
                              ),
                            )
                          : const Text('Hubungkan Intervals.icu'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_connectedResult != null && _syncJobStatus != null) ...[
            const SizedBox(height: 14),
            _SyncProgressCard(
              result: _connectedResult!,
              job: _syncJobStatus!,
            ),
          ],
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Impor File Manual (Arsip > 1 Tahun)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'API Huawei hanya menarik riwayat hingga 1 tahun ke belakang. Unggah file .fit, .tcx, .gpx, atau .zip untuk arsip lama.',
                    style: TextStyle(color: t.muted, fontSize: 12.5, height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _importingFiles ? null : _pickAndUploadFiles,
                    icon: _importingFiles
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.upload_file_rounded),
                    label: Text(
                      _importingFiles
                          ? 'Mengunggah file...'
                          : 'Pilih File (.fit, .tcx, .gpx, .zip)',
                    ),
                  ),
                  if (_fileImportResult != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Impor selesai: ${_fileImportResult!.importedCount} masuk · ${_fileImportResult!.skippedDuplicates} duplikat dilewati',
                      style: AppTheme.tabularNums(
                        TextStyle(
                          color: t.accent,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => context.go('/onboarding/zones'),
            child: Text(
              _connectedResult != null
                  ? 'Lanjut ke Wizard Zona (Berjalan di Latar Belakang)'
                  : 'Lanjut ke Wizard Zona',
            ),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => context.go('/onboarding/zones'),
            child: Text(
              'Lewati untuk sekarang',
              style: TextStyle(color: t.muted, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideStep extends StatelessWidget {
  const _GuideStep({required this.number, required this.text});

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: t.accent.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          child: Text(
            number,
            style: TextStyle(
              color: t.accent,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: t.text, fontSize: 13, height: 1.4),
          ),
        ),
      ],
    );
  }
}

class _SyncProgressCard extends StatelessWidget {
  const _SyncProgressCard({required this.result, required this.job});

  final IntervalsConnectResult result;
  final SyncJobStatus job;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final progress = job.totalItems > 0
        ? (job.processedItems / job.totalItems).clamp(0.0, 1.0)
        : null;

    final statusText = switch (job.status) {
      'done' => 'Impor riwayat selesai (${job.processedItems} item).',
      'failed' => job.errorMessage ?? 'Sebagian impor gagal.',
      'running' =>
        'Mengimpor riwayat (${job.processedItems}/${job.totalItems > 0 ? job.totalItems : '?'})...',
      _ => 'Menyiapkan antrean impor riwayat (non-blocking)...',
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  job.status == 'done'
                      ? Icons.check_circle_rounded
                      : job.status == 'failed'
                          ? Icons.error_outline_rounded
                          : Icons.sync_rounded,
                  color: job.status == 'failed' ? t.hr : t.accent,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Terhubung: ${result.athleteName ?? result.athleteId}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: job.status == 'done' ? 1.0 : progress,
                minHeight: 6,
                backgroundColor: t.surface2,
                color: job.status == 'failed' ? t.hr : t.accent,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              statusText,
              style: AppTheme.tabularNums(
                TextStyle(color: t.muted, fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

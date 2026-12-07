import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/network/dio_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/formatters.dart';
import '../auth/presentation/auth_controller.dart';
import 'data/profile_repository.dart';
import 'presentation/profile_controller.dart';
import 'presentation/widgets/home_tile_prefs_sheet.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _exporting = false;
  bool _deleting = false;

  Future<void> _exportData() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final data =
          await ref.read(profileRepositoryProvider).exportAccountData();
      final prettyJson = const JsonEncoder.withIndent('  ').convert(data);
      String? savedPath;
      try {
        final dir = await getApplicationDocumentsDirectory();
        final ts = DateTime.now().millisecondsSinceEpoch;
        final file = File(p.join(dir.path, 'running_track_export_$ts.json'));
        await file.writeAsString(prettyJson);
        savedPath = file.path;
      } catch (_) {
        // Fallback jika platform/test environment tidak menyediakan path_provider.
      }

      if (!mounted) return;
      setState(() => _exporting = false);
      final messenger = ScaffoldMessenger.of(context);

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text(
            'Ekspor Data Selesai',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                savedPath != null
                    ? 'Seluruh data aktivitas, wellness, rencana latihan, dan gear telah disimpan ke:\n$savedPath'
                    : 'Ekspor JSON siap (${prettyJson.length} karakter). Salin JSON ke clipboard untuk menyimpan salinan Anda.',
                style: const TextStyle(fontSize: 13, height: 1.4),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: prettyJson));
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('JSON ekspor disalin ke clipboard.'),
                  ),
                );
              },
              child: const Text('Salin JSON'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Tutup'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _exporting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(extractApiErrorMessage(error))),
      );
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final t = context.tokens;

    // Konfirmasi tahap 1
    final step1 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Hapus Akun Permanen?',
          style: TextStyle(color: t.hr, fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Seluruh riwayat lari, stream rute GPS, training block, dan pengaturan Anda akan dihapus secara permanen dan tidak dapat dipulihkan.',
          style: TextStyle(fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: t.hr),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Lanjutkan'),
          ),
        ],
      ),
    );
    if (step1 != true || !mounted) return;

    // Konfirmasi tahap 2 (ketik HAPUS)
    final confirmCtrl = TextEditingController();
    final step2 = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final matches = confirmCtrl.text.trim().toUpperCase() == 'HAPUS';
            return AlertDialog(
              title: const Text(
                'Konfirmasi Akhir',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ketik HAPUS untuk mengonfirmasi penghapusan akun permanen:',
                    style: TextStyle(fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: confirmCtrl,
                    autofocus: true,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(hintText: 'HAPUS'),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: t.hr),
                  onPressed:
                      matches ? () => Navigator.of(ctx).pop(true) : null,
                  child: const Text('Hapus Akun Saya'),
                ),
              ],
            );
          },
        );
      },
    );
    confirmCtrl.dispose();
    if (step2 != true || !mounted) return;

    setState(() => _deleting = true);
    try {
      await ref.read(profileRepositoryProvider).deleteAccount();
      await ref.read(authControllerProvider.notifier).logout();
    } catch (error) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(extractApiErrorMessage(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final themeMode = ref.watch(themeModeProvider);
    final authState = ref.watch(authControllerProvider);
    final profileState = ref.watch(profileControllerProvider);
    final settings = profileState.settings;
    final integration = profileState.integrationStatus;
    final isDark = themeMode == ThemeMode.dark;

    final connected =
        integration?.connected ?? authState.intervalsConnected;
    final activeShoes =
        profileState.gears.where((g) => g.isShoe && !g.isRetired).length;
    final activeApparel =
        profileState.gears.where((g) => !g.isShoe && !g.isRetired).length;

    final recalcJob = profileState.recalcJob;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Profil',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
      ),
      body: RefreshIndicator(
        color: t.accent,
        onRefresh: () => ref.read(profileControllerProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (recalcJob != null && !recalcJob.isTerminal) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: t.accent.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Menghitung ulang zona & beban latihan...',
                      style: TextStyle(
                        color: t.accent,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: recalcJob.totalItems > 0
                          ? (recalcJob.processedItems / recalcJob.totalItems)
                              .clamp(0.0, 1.0)
                          : null,
                      color: t.accent,
                    ),
                  ],
                ),
              ),
            ],
            if (authState.user != null) ...[
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: t.accent.withValues(alpha: 0.16),
                    child: Text(
                      authState.user!.name.isNotEmpty
                          ? authState.user!.name[0].toUpperCase()
                          : 'R',
                      style: TextStyle(
                        color: t.accent,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  title: Text(
                    authState.user!.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    authState.user!.email,
                    style: TextStyle(color: t.muted, fontSize: 13),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Koneksi & Sinkronisasi
            _SectionHeader('KONEKSI & SINKRONISASI'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    onTap: () => context.push('/onboarding/intervals'),
                    leading: Icon(
                      connected
                          ? Icons.cloud_done_outlined
                          : Icons.cloud_off_outlined,
                      color: connected ? t.accent : t.muted,
                    ),
                    title: const Text(
                      'Intervals.icu & Impor File',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      connected
                          ? 'Terhubung · ${formatRelativeSyncTime(integration?.lastSyncAt)}'
                          : 'Belum terhubung · Impor .fit/.tcx/.gpx/.zip',
                      style: TextStyle(color: t.muted, fontSize: 12.5),
                    ),
                    trailing: Icon(Icons.chevron_right, color: t.muted),
                  ),
                  if (connected) ...[
                    Divider(height: 1, color: t.line),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                      child: SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: profileState.isSyncing
                              ? null
                              : () async {
                                  final ok = await ref
                                      .read(profileControllerProvider.notifier)
                                      .triggerManualSync();
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        ok
                                            ? 'Sinkronisasi manual selesai.'
                                            : 'Gagal menyinkronkan data.',
                                      ),
                                    ),
                                  );
                                },
                          icon: profileState.isSyncing
                              ? SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: t.accent,
                                  ),
                                )
                              : const Icon(Icons.sync_rounded, size: 18),
                          label: Text(
                            profileState.isSyncing
                                ? 'Menyinkronkan...'
                                : 'Sinkronkan Sekarang',
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Zona & Gear
            _SectionHeader('ZONA LATIHAN & GEAR'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    onTap: () => context.push('/profile/zones'),
                    leading: Icon(Icons.tune_rounded, color: t.pace),
                    title: const Text(
                      'Zona & Ambang Dasar',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      settings != null
                          ? [
                              settings.zoneModelLabel,
                              if (settings.lthr != null)
                                'LTHR ${settings.lthr}',
                              if (settings.thresholdPaceSec != null)
                                'TP ${formatPace(settings.thresholdPaceSec, includeUnit: false)}',
                            ].join(' · ')
                          : 'Zone Model (HR Zones / LTHR), HR Max, Threshold Pace',
                      style: AppTheme.tabularNums(
                        TextStyle(color: t.muted, fontSize: 12.5),
                      ),
                    ),
                    trailing: Icon(Icons.chevron_right, color: t.muted),
                  ),
                  Divider(height: 1, color: t.line),
                  ListTile(
                    onTap: () => context.push('/profile/gears'),
                    leading:
                        Icon(Icons.directions_run_rounded, color: t.accent),
                    title: const Text(
                      'Gear (Sepatu & Pakaian)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '$activeShoes sepatu aktif · $activeApparel pakaian aktif',
                      style: AppTheme.tabularNums(
                        TextStyle(color: t.muted, fontSize: 12.5),
                      ),
                    ),
                    trailing: Icon(Icons.chevron_right, color: t.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Preferensi & Privasi
            _SectionHeader('PREFERENSI & PRIVASI'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text(
                      'Tema Gelap (Dark-First)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      isDark ? 'Aktif (utama)' : 'Tema Terang aktif',
                      style: TextStyle(color: t.muted, fontSize: 12.5),
                    ),
                    value: isDark,
                    activeThumbColor: t.accent,
                    onChanged: (enabled) {
                      final nextTheme = enabled ? 'dark' : 'light';
                      ref.read(themeModeProvider.notifier).state =
                          enabled ? ThemeMode.dark : ThemeMode.light;
                      ref
                          .read(profileControllerProvider.notifier)
                          .updateSettings({'theme': nextTheme});
                    },
                  ),
                  Divider(height: 1, color: t.line),
                  ListTile(
                    onTap: () => showHomeTilePrefsSheet(
                      context,
                      currentPrefs: settings?.homeTilePrefs,
                      onSave: (nextPrefs) => ref
                          .read(profileControllerProvider.notifier)
                          .updateSettings({
                        'homeTilePrefs': nextPrefs.toJson(),
                      }),
                    ),
                    leading:
                        Icon(Icons.dashboard_customize_outlined, color: t.muted),
                    title: const Text(
                      'Atur Tile Beranda',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      'Visibilitas & urutan 4 kartu status',
                      style: TextStyle(color: t.muted, fontSize: 12.5),
                    ),
                    trailing: Icon(Icons.chevron_right, color: t.muted),
                  ),
                  Divider(height: 1, color: t.line),
                  ListTile(
                    onTap: _exporting ? null : _exportData,
                    leading: Icon(Icons.download_rounded, color: t.muted),
                    title: const Text(
                      'Ekspor Data Saya',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      _exporting
                          ? 'Menyiapkan arsip JSON...'
                          : 'Unduh seluruh aktivitas, rencana & profil (JSON)',
                      style: TextStyle(color: t.muted, fontSize: 12.5),
                    ),
                    trailing: _exporting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(Icons.chevron_right, color: t.muted),
                  ),
                  Divider(height: 1, color: t.line),
                  ListTile(
                    onTap: _deleting ? null : _confirmDeleteAccount,
                    leading: Icon(Icons.delete_forever_outlined, color: t.hr),
                    title: Text(
                      'Hapus Akun Permanen',
                      style: TextStyle(
                        color: t.hr,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      'Hapus akun beserta seluruh data kesehatan',
                      style: TextStyle(color: t.muted, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () async {
                await ref.read(authControllerProvider.notifier).logout();
              },
              icon: Icon(Icons.logout_rounded, color: t.hr),
              label: Text(
                'Keluar (Logout)',
                style: TextStyle(color: t.hr, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Text(
      title,
      style: TextStyle(
        color: t.muted,
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.7,
      ),
    );
  }
}

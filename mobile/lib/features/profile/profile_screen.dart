import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../auth/presentation/auth_controller.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final themeMode = ref.watch(themeModeProvider);
    final authState = ref.watch(authControllerProvider);
    final isDark = themeMode == ThemeMode.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Profil',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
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
            const SizedBox(height: 12),
          ],
          Card(
            child: SwitchListTile(
              title: const Text(
                'Tema Gelap (Dark-First)',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                isDark ? 'Aktif (utama)' : 'Tema Terang aktif',
                style: TextStyle(color: t.muted, fontSize: 13),
              ),
              value: isDark,
              activeThumbColor: t.accent,
              onChanged: (enabled) {
                ref.read(themeModeProvider.notifier).state =
                    enabled ? ThemeMode.dark : ThemeMode.light;
              },
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              onTap: () => context.push('/onboarding/intervals'),
              title: const Text(
                'Hubungkan Intervals.icu / Impor File',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                authState.intervalsConnected
                    ? 'Terhubung · Kelola koneksi atau impor arsip .fit/.tcx/.gpx/.zip'
                    : 'Belum terhubung · Tautkan Huawei Health → Intervals.icu',
                style: TextStyle(color: t.muted, fontSize: 13),
              ),
              trailing: Icon(Icons.chevron_right, color: t.muted),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              onTap: () => context.push('/onboarding/zones'),
              title: const Text(
                'Pengaturan Zona',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Zone Model (default HR Zones / LTHR), Threshold Pace, & HR Max',
                style: TextStyle(color: t.muted, fontSize: 13),
              ),
              trailing: Icon(Icons.chevron_right, color: t.muted),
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
    );
  }
}

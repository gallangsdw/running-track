import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final themeMode = ref.watch(themeModeProvider);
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
              title: const Text(
                'Koneksi Intervals.icu',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Siap dihubungkan pada Milestone M1',
                style: TextStyle(color: t.muted, fontSize: 13),
              ),
              trailing: Icon(Icons.chevron_right, color: t.muted),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              title: const Text(
                'Zone Model & Threshold',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Default: % Threshold Pace',
                style: TextStyle(color: t.muted, fontSize: 13),
              ),
              trailing: Icon(Icons.chevron_right, color: t.muted),
            ),
          ),
        ],
      ),
    );
  }
}

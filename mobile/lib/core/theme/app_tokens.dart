import 'package:material_ui/material_ui.dart';

/// Design tokens warna Running Track selaras dengan `style_tile.html` (Dark-first, Calm Data).
@immutable
class AppColorTokens extends ThemeExtension<AppColorTokens> {
  const AppColorTokens({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.line,
    required this.text,
    required this.muted,
    required this.accent,
    required this.accentInk,
    required this.pace,
    required this.hr,
    required this.elev,
    required this.fatigue,
    required this.warning,
    required this.z1,
    required this.z2,
    required this.z3,
    required this.z4,
    required this.z5,
  });

  final Color bg;
  final Color surface;
  final Color surface2;
  final Color line;
  final Color text;
  final Color muted;
  final Color accent;
  final Color accentInk;
  final Color pace;
  final Color hr;
  final Color elev;
  final Color fatigue;
  final Color warning;
  final Color z1;
  final Color z2;
  final Color z3;
  final Color z4;
  final Color z5;

  Color get success => accent;
  Color get danger => hr;

  Color zoneColor(int zone) {
    switch (zone) {
      case 1:
        return z1;
      case 2:
        return z2;
      case 3:
        return z3;
      case 4:
        return z4;
      case 5:
        return z5;
      default:
        return muted;
    }
  }

  Color impactLevelColor(String level) {
    switch (level) {
      case 'ringan':
        return z2;
      case 'sedang':
        return accent;
      case 'berat':
        return z4;
      case 'sangat_berat':
        return z5;
      default:
        return muted;
    }
  }

  Color factorStatusColor(String status) {
    switch (status) {
      case 'pass':
      case 'good':
        return accent;
      case 'moderate':
        return z3;
      case 'warn':
        return z4;
      case 'high':
        return z5;
      default:
        return muted;
    }
  }

  Color readinessColor(String? status) {
    switch (status) {
      case 'optimal':
        return accent;
      case 'cukup':
      case 'moderate':
        return warning;
      case 'perlu_pulih':
      case 'low':
        return hr;
      default:
        return muted;
    }
  }

  static const AppColorTokens dark = AppColorTokens(
    bg: Color(0xFF121417),
    surface: Color(0xFF1B1F24),
    surface2: Color(0xFF242A31),
    line: Color(0xFF2C333B),
    text: Color(0xFFEEF1F4),
    muted: Color(0xFF8B95A1),
    accent: Color(0xFF4ADE80),
    accentInk: Color(0xFF06210F),
    pace: Color(0xFF5AA9FF),
    hr: Color(0xFFFF6B6B),
    elev: Color(0xFF8B95A1),
    fatigue: Color(0xFFA78BFA),
    warning: Color(0xFFFACC15),
    z1: Color(0xFF7DD3FC),
    z2: Color(0xFF5EEAD4),
    z3: Color(0xFFFDE047),
    z4: Color(0xFFFB923C),
    z5: Color(0xFFF87171),
  );

  static const AppColorTokens light = AppColorTokens(
    bg: Color(0xFFF6F7F9),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFEEF1F4),
    line: Color(0xFFE1E5EA),
    text: Color(0xFF14181D),
    muted: Color(0xFF667180),
    accent: Color(0xFF16A34A),
    accentInk: Color(0xFFFFFFFF),
    pace: Color(0xFF2563EB),
    hr: Color(0xFFE5484D),
    elev: Color(0xFF667180),
    fatigue: Color(0xFF7C3AED),
    warning: Color(0xFFCA8A04),
    z1: Color(0xFF0EA5E9),
    z2: Color(0xFF14B8A6),
    z3: Color(0xFFCA8A04),
    z4: Color(0xFFEA580C),
    z5: Color(0xFFDC2626),
  );

  @override
  AppColorTokens copyWith({
    Color? bg,
    Color? surface,
    Color? surface2,
    Color? line,
    Color? text,
    Color? muted,
    Color? accent,
    Color? accentInk,
    Color? pace,
    Color? hr,
    Color? elev,
    Color? fatigue,
    Color? warning,
    Color? z1,
    Color? z2,
    Color? z3,
    Color? z4,
    Color? z5,
  }) {
    return AppColorTokens(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surface2: surface2 ?? this.surface2,
      line: line ?? this.line,
      text: text ?? this.text,
      muted: muted ?? this.muted,
      accent: accent ?? this.accent,
      accentInk: accentInk ?? this.accentInk,
      pace: pace ?? this.pace,
      hr: hr ?? this.hr,
      elev: elev ?? this.elev,
      fatigue: fatigue ?? this.fatigue,
      warning: warning ?? this.warning,
      z1: z1 ?? this.z1,
      z2: z2 ?? this.z2,
      z3: z3 ?? this.z3,
      z4: z4 ?? this.z4,
      z5: z5 ?? this.z5,
    );
  }

  @override
  AppColorTokens lerp(ThemeExtension<AppColorTokens>? other, double t) {
    if (other is! AppColorTokens) return this;
    return AppColorTokens(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surface2: Color.lerp(surface2, other.surface2, t)!,
      line: Color.lerp(line, other.line, t)!,
      text: Color.lerp(text, other.text, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentInk: Color.lerp(accentInk, other.accentInk, t)!,
      pace: Color.lerp(pace, other.pace, t)!,
      hr: Color.lerp(hr, other.hr, t)!,
      elev: Color.lerp(elev, other.elev, t)!,
      fatigue: Color.lerp(fatigue, other.fatigue, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      z1: Color.lerp(z1, other.z1, t)!,
      z2: Color.lerp(z2, other.z2, t)!,
      z3: Color.lerp(z3, other.z3, t)!,
      z4: Color.lerp(z4, other.z4, t)!,
      z5: Color.lerp(z5, other.z5, t)!,
    );
  }
}

extension AppTokensContext on BuildContext {
  AppColorTokens get tokens =>
      Theme.of(this).extension<AppColorTokens>() ?? AppColorTokens.dark;
}

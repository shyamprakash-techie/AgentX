import 'package:flutter/material.dart';

/// Metadata + full matte color palette for each selectable AgentX theme.
class AgentXThemePreset {
  final String id;
  final String label;
  final String tagline;
  final bool isDark;
  final Color canvas;
  final Color navBar;
  final Color card;
  final Color elevated;
  final Color border;
  final Color borderSoft;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color cyan; // primary accent
  final Color blue; // secondary accent
  final Color verified;
  final Color warn;
  final Color error;
  final Color onAccent;
  final Color logoTileBg;
  final Color logoTileBorder;

  const AgentXThemePreset({
    required this.id,
    required this.label,
    required this.tagline,
    required this.isDark,
    required this.canvas,
    required this.navBar,
    required this.card,
    required this.elevated,
    required this.border,
    required this.borderSoft,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.cyan,
    required this.blue,
    required this.verified,
    required this.warn,
    required this.error,
    required this.onAccent,
    required this.logoTileBg,
    required this.logoTileBorder,
  });
}

const List<AgentXThemePreset> agentXThemes = [
  AgentXThemePreset(
    id: 'dark',
    label: 'Dark',
    tagline: 'OLED Emerald',
    isDark: true,
    canvas: Color(0xFF000000),
    navBar: Color(0xFF050606),
    card: Color(0xFF0C0E0D),
    elevated: Color(0xFF141816),
    border: Color(0xFF232A27),
    borderSoft: Color(0xFF1A201D),
    textPrimary: Color(0xFFEDEDEB),
    textSecondary: Color(0xFF9BA5A0),
    textMuted: Color(0xFF636D68),
    cyan: Color(0xFF4F9D7A),
    blue: Color(0xFF33614D),
    verified: Color(0xFF5FB08A),
    warn: Color(0xFFB58062),
    error: Color(0xFFC26464),
    onAccent: Colors.black,
    logoTileBg: Color(0xFF0E1210),
    logoTileBorder: Color(0xFF28322E),
  ),
  AgentXThemePreset(
    id: 'light',
    label: 'Light',
    tagline: 'Sage White',
    isDark: false,
    canvas: Color(0xFFF4F6F5),
    navBar: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    elevated: Color(0xFFE9EEEC),
    border: Color(0xFFCFD8D3),
    borderSoft: Color(0xFFE1E7E4),
    textPrimary: Color(0xFF141A17),
    textSecondary: Color(0xFF525E58),
    textMuted: Color(0xFF7B8781),
    cyan: Color(0xFF2F7A5A),
    blue: Color(0xFF245E45),
    verified: Color(0xFF2C7A57),
    warn: Color(0xFFA26846),
    error: Color(0xFFB34B4B),
    onAccent: Colors.white,
    logoTileBg: Color(0xFFEDF2EF),
    logoTileBorder: Color(0xFFC5D0CA),
  ),
  AgentXThemePreset(
    id: 'royal_dark',
    label: 'Royal',
    tagline: 'Midnight Blue',
    isDark: true,
    canvas: Color(0xFF060911),
    navBar: Color(0xFF0A0F1A),
    card: Color(0xFF0D121D),
    elevated: Color(0xFF151C2B),
    border: Color(0xFF242F44),
    borderSoft: Color(0xFF1B2436),
    textPrimary: Color(0xFFEDF0F7),
    textSecondary: Color(0xFF9AA5BA),
    textMuted: Color(0xFF63708A),
    cyan: Color(0xFF658CE0),
    blue: Color(0xFF3D5B9E),
    verified: Color(0xFF5EA88A),
    warn: Color(0xFFB88A65),
    error: Color(0xFFC2656A),
    onAccent: Color(0xFF060911),
    logoTileBg: Color(0xFF0F1624),
    logoTileBorder: Color(0xFF283752),
  ),
  AgentXThemePreset(
    id: 'royal_light',
    label: 'Frost',
    tagline: 'Royal Porcelain',
    isDark: false,
    canvas: Color(0xFFF3F5FA),
    navBar: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    elevated: Color(0xFFE6EBF5),
    border: Color(0xFFCBD4E5),
    borderSoft: Color(0xFFDEE5F1),
    textPrimary: Color(0xFF131A29),
    textSecondary: Color(0xFF4B576E),
    textMuted: Color(0xFF738099),
    cyan: Color(0xFF2E52A3),
    blue: Color(0xFF213D7D),
    verified: Color(0xFF2A7557),
    warn: Color(0xFFA26B46),
    error: Color(0xFFB0484D),
    onAccent: Colors.white,
    logoTileBg: Color(0xFFEAEFFA),
    logoTileBorder: Color(0xFFC2CCE0),
  ),
];

AgentXThemePreset resolveAgentXTheme(String id) {
  final normalized = id.trim().toLowerCase();
  return agentXThemes.firstWhere(
    (t) => t.id == normalized,
    orElse: () => agentXThemes.first,
  );
}

/// AgentX Matte Palette — Supports Dark, Light, Royal (Dark), and Frost (Light).
class AgentXColors {
  AgentXColors._();

  static AgentXThemePreset current = agentXThemes.first;

  static String get themeId => current.id;
  static bool get isDark => current.isDark;
  static set isDark(bool value) {
    if (value && !current.isDark) current = resolveAgentXTheme('dark');
    if (!value && current.isDark) current = resolveAgentXTheme('light');
  }

  static Color get canvas => current.canvas;
  static Color get navBar => current.navBar;
  static Color get card => current.card;
  static Color get elevated => current.elevated;
  static Color get border => current.border;
  static Color get borderSoft => current.borderSoft;

  static Color get textPrimary => current.textPrimary;
  static Color get textSecondary => current.textSecondary;
  static Color get textMuted => current.textMuted;

  static Color get cyan => current.cyan;
  static Color get blue => current.blue;
  static Color get verified => current.verified;
  static Color get warn => current.warn;
  static Color get error => current.error;

  static Color get onAccent => current.onAccent;
  static Color get logoTileBg => current.logoTileBg;
  static Color get logoTileBorder => current.logoTileBorder;
}

ThemeData buildAgentXTheme({bool? isDark, String? themeId}) {
  final preset = themeId != null
      ? resolveAgentXTheme(themeId)
      : resolveAgentXTheme((isDark ?? true) ? 'dark' : 'light');
  AgentXColors.current = preset;

  final scheme = preset.isDark
      ? ColorScheme.dark(
          primary: preset.cyan,
          onPrimary: preset.onAccent,
          secondary: preset.blue,
          onSecondary: preset.textPrimary,
          surface: preset.card,
          onSurface: preset.textPrimary,
          error: preset.error,
          onError: Colors.black,
        )
      : ColorScheme.light(
          primary: preset.cyan,
          onPrimary: preset.onAccent,
          secondary: preset.blue,
          onSecondary: Colors.white,
          surface: preset.card,
          onSurface: preset.textPrimary,
          error: preset.error,
          onError: Colors.white,
        );

  return ThemeData(
    useMaterial3: true,
    brightness: preset.isDark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: preset.canvas,
    canvasColor: preset.canvas,
    dialogTheme: DialogThemeData(
      backgroundColor: preset.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: preset.border),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: preset.card,
      modalBackgroundColor: preset.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: preset.canvas,
      foregroundColor: preset.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: preset.textPrimary,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
    ),
    cardTheme: CardThemeData(
      color: preset.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: preset.borderSoft),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: preset.navBar,
      indicatorColor: preset.elevated,
      surfaceTintColor: Colors.transparent,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? preset.textPrimary : preset.textMuted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? preset.cyan : preset.textMuted,
        );
      }),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: preset.canvas,
      hintStyle: TextStyle(color: preset.textMuted),
      labelStyle: TextStyle(color: preset.textSecondary),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: preset.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: preset.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: preset.cyan, width: 1.5),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: preset.borderSoft,
      thickness: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: preset.elevated,
      contentTextStyle: TextStyle(
        color: preset.textPrimary,
        fontWeight: FontWeight.w500,
        fontSize: 13,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: preset.border),
      ),
    ),
  );
}

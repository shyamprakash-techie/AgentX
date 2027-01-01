import 'package:flutter/material.dart';

/// AgentX Matte Emerald Theme — Supports Pure Black OLED Dark & Clean Matte Light.
class AgentXColors {
  AgentXColors._();

  static bool isDark = true;

  static Color get canvas =>
      isDark ? const Color(0xFF000000) : const Color(0xFFF4F6F5);
  static Color get navBar =>
      isDark ? const Color(0xFF050606) : const Color(0xFFFFFFFF);
  static Color get card =>
      isDark ? const Color(0xFF0C0E0D) : const Color(0xFFFFFFFF);
  static Color get elevated =>
      isDark ? const Color(0xFF141816) : const Color(0xFFE9EEEC);
  static Color get border =>
      isDark ? const Color(0xFF232A27) : const Color(0xFFCFD8D3);
  static Color get borderSoft =>
      isDark ? const Color(0xFF1A201D) : const Color(0xFFE1E7E4);

  static Color get textPrimary =>
      isDark ? const Color(0xFFEDEDEB) : const Color(0xFF141A17);
  static Color get textSecondary =>
      isDark ? const Color(0xFF9BA5A0) : const Color(0xFF525E58);
  static Color get textMuted =>
      isDark ? const Color(0xFF636D68) : const Color(0xFF7B8781);

  // Matte emerald primary & deep sage secondary (no blue or yellow)
  static Color get cyan =>
      isDark ? const Color(0xFF4F9D7A) : const Color(0xFF2F7A5A);
  static Color get blue =>
      isDark ? const Color(0xFF33614D) : const Color(0xFF245E45);
  static Color get verified =>
      isDark ? const Color(0xFF5FB08A) : const Color(0xFF2C7A57);
  static Color get warn =>
      isDark ? const Color(0xFFB58062) : const Color(0xFFA26846);
  static Color get error =>
      isDark ? const Color(0xFFC26464) : const Color(0xFFB34B4B);

  static Color get onAccent => isDark ? Colors.black : Colors.white;
  static Color get logoTileBg =>
      isDark ? const Color(0xFF0E1210) : const Color(0xFFEDF2EF);
  static Color get logoTileBorder =>
      isDark ? const Color(0xFF28322E) : const Color(0xFFC5D0CA);
}

ThemeData buildAgentXTheme({required bool isDark}) {
  AgentXColors.isDark = isDark;

  final scheme = isDark
      ? ColorScheme.dark(
          primary: AgentXColors.cyan,
          onPrimary: AgentXColors.onAccent,
          secondary: AgentXColors.blue,
          onSecondary: AgentXColors.textPrimary,
          surface: AgentXColors.card,
          onSurface: AgentXColors.textPrimary,
          error: AgentXColors.error,
          onError: Colors.black,
        )
      : ColorScheme.light(
          primary: AgentXColors.cyan,
          onPrimary: AgentXColors.onAccent,
          secondary: AgentXColors.blue,
          onSecondary: Colors.white,
          surface: AgentXColors.card,
          onSurface: AgentXColors.textPrimary,
          error: AgentXColors.error,
          onError: Colors.white,
        );

  return ThemeData(
    useMaterial3: true,
    brightness: isDark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: AgentXColors.canvas,
    canvasColor: AgentXColors.canvas,
    dialogTheme: DialogThemeData(
      backgroundColor: AgentXColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AgentXColors.border),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AgentXColors.card,
      modalBackgroundColor: AgentXColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AgentXColors.canvas,
      foregroundColor: AgentXColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: AgentXColors.textPrimary,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
    ),
    cardTheme: CardThemeData(
      color: AgentXColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AgentXColors.borderSoft),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AgentXColors.navBar,
      indicatorColor: AgentXColors.elevated,
      surfaceTintColor: Colors.transparent,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? AgentXColors.textPrimary : AgentXColors.textMuted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? AgentXColors.cyan : AgentXColors.textMuted,
        );
      }),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AgentXColors.canvas,
      hintStyle: TextStyle(color: AgentXColors.textMuted),
      labelStyle: TextStyle(color: AgentXColors.textSecondary),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AgentXColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AgentXColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AgentXColors.cyan, width: 1.5),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: AgentXColors.borderSoft,
      thickness: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AgentXColors.elevated,
      contentTextStyle: TextStyle(
        color: AgentXColors.textPrimary,
        fontWeight: FontWeight.w500,
        fontSize: 13,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AgentXColors.border),
      ),
    ),
  );
}

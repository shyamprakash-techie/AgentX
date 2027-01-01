import 'package:flutter/material.dart';

/// AgentX Pure Black AMOLED Theme
class AgentXColors {
  AgentXColors._();

  static const Color canvas = Color(0xFF000000);
  static const Color navBar = Color(0xFF050507);
  static const Color card = Color(0xFF0E0E11);
  static const Color elevated = Color(0xFF17171C);
  static const Color border = Color(0xFF27272F);
  static const Color borderSoft = Color(0xFF1F1F26);

  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFA1A1AA);
  static const Color textMuted = Color(0xFF6E6E77);

  static const Color cyan = Color(0xFF2BD2DC);
  static const Color blue = Color(0xFF4189FF);
  static const Color verified = Color(0xFF34D399);
  static const Color warn = Color(0xFFFBBF24);
  static const Color error = Color(0xFFF87171);
}

ThemeData buildAgentXTheme() {
  const scheme = ColorScheme.dark(
    primary: AgentXColors.cyan,
    onPrimary: Color(0xFF000000),
    secondary: AgentXColors.blue,
    onSecondary: AgentXColors.textPrimary,
    surface: AgentXColors.card,
    onSurface: AgentXColors.textPrimary,
    error: AgentXColors.error,
    onError: Color(0xFF000000),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AgentXColors.canvas,
    canvasColor: AgentXColors.canvas,
    dialogTheme: DialogThemeData(
      backgroundColor: AgentXColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AgentXColors.border),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AgentXColors.card,
      modalBackgroundColor: AgentXColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    appBarTheme: const AppBarTheme(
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
        side: const BorderSide(color: AgentXColors.borderSoft),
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
      hintStyle: const TextStyle(color: AgentXColors.textMuted),
      labelStyle: const TextStyle(color: AgentXColors.textSecondary),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AgentXColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AgentXColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AgentXColors.cyan, width: 1.5),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: AgentXColors.borderSoft,
      thickness: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AgentXColors.elevated,
      contentTextStyle: const TextStyle(
        color: AgentXColors.textPrimary,
        fontWeight: FontWeight.w500,
        fontSize: 13,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AgentXColors.border),
      ),
    ),
  );
}

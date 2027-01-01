import 'package:flutter/material.dart';

/// AgentX Design System — matched directly to AgentX_Hackathon_Presentation.pptx
class AgentXColors {
  AgentXColors._();

  static const Color canvas = Color(0xFF0A1224);
  static const Color navBar = Color(0xFF0D172C);
  static const Color card = Color(0xFF132039);
  static const Color elevated = Color(0xFF182B48);
  static const Color border = Color(0xFF253B5F);
  static const Color borderSoft = Color(0x26AEBED6);

  static const Color textPrimary = Color(0xFFF1F6FF);
  static const Color textSecondary = Color(0xFFAEBED6);
  static const Color textMuted = Color(0xFF7D93B5);

  static const Color cyan = Color(0xFF2BD2DC);
  static const Color blue = Color(0xFF4189FF);
  static const Color verified = Color(0xFF5DDCA7);
  static const Color warn = Color(0xFFFFB75B);
  static const Color error = Color(0xFFFF6B7A);
}

ThemeData buildAgentXTheme() {
  const scheme = ColorScheme.dark(
    primary: AgentXColors.cyan,
    onPrimary: Color(0xFF06101F),
    secondary: AgentXColors.blue,
    onSecondary: AgentXColors.textPrimary,
    surface: AgentXColors.card,
    onSurface: AgentXColors.textPrimary,
    error: AgentXColors.error,
    onError: Color(0xFF1C0508),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AgentXColors.canvas,
    canvasColor: AgentXColors.canvas,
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
      indicatorColor: AgentXColors.cyan.withValues(alpha: 0.16),
      surfaceTintColor: Colors.transparent,
      height: 70,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? AgentXColors.cyan : AgentXColors.textMuted,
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AgentXColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AgentXColors.borderSoft),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AgentXColors.cyan, width: 1.5),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AgentXColors.elevated,
      contentTextStyle: const TextStyle(
        color: AgentXColors.textPrimary,
        fontWeight: FontWeight.w500,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AgentXColors.border),
      ),
    ),
  );
}

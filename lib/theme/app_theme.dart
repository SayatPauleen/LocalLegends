import 'package:flutter/material.dart';

/// The app's colors in one theme (plan C1: light and dark).
class AppPalette {
  const AppPalette({
    required this.cream,
    required this.ink,
    required this.terracotta,
    required this.teal,
    required this.border,
    required this.muted,
    required this.surface,
    required this.tealTint,
    required this.errorTint,
    required this.errorText,
    required this.locked,
  });

  /// Page background.
  final Color cream;

  /// Main text.
  final Color ink;
  final Color terracotta;
  final Color teal;
  final Color border;

  /// Secondary text.
  final Color muted;

  /// Cards, sheets and text fields (white in the light theme).
  final Color surface;

  /// Light teal background (highlighted year, map preview).
  final Color tealTint;

  /// "Offline" banner background and its text.
  final Color errorTint;
  final Color errorText;

  /// Background of a badge not earned yet.
  final Color locked;

  static const light = AppPalette(
    cream: Color(0xFFFBF6EE),
    ink: Color(0xFF2B2118),
    terracotta: Color(0xFFA8431F),
    teal: Color(0xFF1F6F6B),
    border: Color(0xFFE8DCCB),
    muted: Color(0xFF6B5A4A),
    surface: Colors.white,
    tealTint: Color(0xFFE4EFEA),
    errorTint: Color(0xFFFDECEA),
    errorText: Color(0xFFB3261E),
    locked: Color(0xFFF1EDE7),
  );

  /// Same warm colors, darker background; terracotta and teal a little
  /// lighter so they stay readable on it.
  static const dark = AppPalette(
    cream: Color(0xFF1C1712),
    ink: Color(0xFFF3EADF),
    terracotta: Color(0xFFD06A44),
    teal: Color(0xFF3A938C),
    border: Color(0xFF3D332A),
    muted: Color(0xFFB9A896),
    surface: Color(0xFF29221B),
    tealTint: Color(0xFF1E3431),
    errorTint: Color(0xFF3E2220),
    errorText: Color(0xFFF2B8B5),
    locked: Color(0xFF332A22),
  );
}

/// The current theme's colors. Screens use these everywhere, e.g.
/// `AppColors.ink`. [isDark] is set by LocalLegendsApp (main.dart) when
/// the theme changes, and the app then redraws every screen.
class AppColors {
  static bool isDark = false;

  static AppPalette get palette => isDark ? AppPalette.dark : AppPalette.light;

  static Color get cream => palette.cream;
  static Color get ink => palette.ink;
  static Color get terracotta => palette.terracotta;
  static Color get teal => palette.teal;
  static Color get border => palette.border;
  static Color get muted => palette.muted;
  static Color get surface => palette.surface;
  static Color get tealTint => palette.tealTint;
  static Color get errorTint => palette.errorTint;
  static Color get errorText => palette.errorText;
  static Color get locked => palette.locked;
}

ThemeData buildAppTheme([Brightness brightness = Brightness.light]) {
  final p = brightness == Brightness.dark ? AppPalette.dark : AppPalette.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: p.terracotta,
    brightness: brightness,
    primary: p.terracotta,
    onPrimary: Colors.white,
    secondary: p.teal,
    onSecondary: Colors.white,
    surface: p.surface,
    onSurface: p.ink,
  );
  final outline = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: p.border),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    // Poppins, as in the Figma wireframe. Bundled in assets/fonts (OFL).
    fontFamily: 'Poppins',
    colorScheme: scheme,
    scaffoldBackgroundColor: p.cream,
    appBarTheme: AppBarTheme(backgroundColor: p.cream, foregroundColor: p.ink),
    dividerColor: p.border,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      border: outline,
      enabledBorder: outline,
      focusedBorder: outline.copyWith(
        borderSide: BorderSide(color: p.terracotta, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        backgroundColor: p.terracotta,
        foregroundColor: Colors.white,
        // Pill-shaped, as the buttons in the Figma wireframe.
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
    ),
  );
}

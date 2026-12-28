import 'package:flutter/material.dart';

/// One accent, big tap targets, and warnings loud enough to read on a site
/// with the sun on the screen.
class AppTheme {
  AppTheme._();

  static const Color accent = Color(0xFF0F5E59);
  static const double tapTarget = 48;

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness);
    final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: 'Roboto');
    return base.copyWith(
      inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), isDense: true),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(64, tapTarget)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: const Size(64, tapTarget)),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: scheme.surfaceContainerLow,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }

  /// The ink for a blocking problem. Lighter in dark mode so it stays loud.
  static Color blockInk(ColorScheme s) => s.brightness == Brightness.dark ? const Color(0xFFFF8A80) : const Color(0xFF8A1C1C);
  static Color warnInk(ColorScheme s) => s.brightness == Brightness.dark ? const Color(0xFFFFC777) : const Color(0xFF7A4E12);
}

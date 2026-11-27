import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Distrito Hidráulico: lenguaje visual inspirado en materiales,
/// herramientas y talleres, no en una plantilla de e-commerce.
abstract final class CraftPalette {
  static const petroleum = Color(0xFF173B32);
  static const copper = Color(0xFFD75A38);
  static const copperDark = Color(0xFFAD3D25);
  static const onCopper = Color(0xFF111A12);
  static const lime = Color(0xFFD3E78A);
  static const bone = Color(0xFFF5F0E6);
  static const parchment = Color(0xFFE9E2D4);
  static const sage = Color(0xFFC8D1BD);
  static const ink = Color(0xFF202C27);
  static const quiet = Color(0xFF535E55);
  static const line = Color(0xFFD5CDBD);
  static const cream = Color(0xFFFFFBF2);
}

abstract final class CraftType {
  static TextStyle display({
    double size = 46,
    Color color = CraftPalette.ink,
    double height = 1.0,
  }) => GoogleFonts.barlowCondensed(
    fontSize: size,
    height: height,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    color: color,
  );

  static TextStyle label({
    double size = 12,
    Color color = CraftPalette.ink,
    FontWeight weight = FontWeight.w800,
    double spacing = 0.7,
  }) => GoogleFonts.manrope(
    fontWeight: weight,
    fontSize: size,
    letterSpacing: spacing,
    color: color,
  );

  static TextStyle body({
    double size = 14,
    Color color = CraftPalette.ink,
    FontWeight weight = FontWeight.w500,
    double height = 1.4,
  }) => GoogleFonts.manrope(
    fontWeight: weight, fontSize: size,
    height: height, color: color,
  );
}

ThemeData craftcitoTheme() {
  final base = ThemeData(useMaterial3: true);
  final text = GoogleFonts.manropeTextTheme(base.textTheme);
  return base.copyWith(
    scaffoldBackgroundColor: CraftPalette.bone,
    canvasColor: CraftPalette.bone,
    colorScheme: const ColorScheme.light(
      primary: CraftPalette.petroleum,
      onPrimary: CraftPalette.cream,
      secondary: CraftPalette.copper,
      onSecondary: CraftPalette.ink,
      surface: CraftPalette.cream,
      onSurface: CraftPalette.ink,
      error: Color(0xFFA52B25),
      onError: Colors.white,
      outline: CraftPalette.line,
    ),
    textTheme: text.copyWith(
      displayLarge: CraftType.display(size: 60),
      displayMedium: CraftType.display(size: 48),
      headlineLarge: CraftType.display(size: 41),
      headlineMedium: CraftType.display(size: 32),
      headlineSmall: CraftType.display(size: 26),
      titleLarge: CraftType.body(size: 19, weight: FontWeight.w800),
      titleMedium: CraftType.body(size: 16, weight: FontWeight.w800),
      bodyLarge: CraftType.body(size: 16),
      bodyMedium: CraftType.body(size: 14),
      labelLarge: CraftType.label(size: 13, spacing: 0.1),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: CraftPalette.petroleum,
      foregroundColor: CraftPalette.cream,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: CraftPalette.cream,
      indicatorColor: CraftPalette.lime,
    ),
    cardTheme: CardThemeData(
      color: CraftPalette.cream,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: CraftPalette.line),
      ),
    ),
    dividerTheme: const DividerThemeData(color: CraftPalette.line),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: CraftPalette.cream,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 17, vertical: 16,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: CraftPalette.petroleum, width: 1.8,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: CraftPalette.line),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: CraftPalette.petroleum,
        foregroundColor: CraftPalette.cream,
        minimumSize: const Size(50, 48),
        textStyle: CraftType.label(size: 13, color: CraftPalette.cream),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    ),
  );
}

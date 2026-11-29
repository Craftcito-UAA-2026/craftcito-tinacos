import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Identidad Craftcito: azul noche, turquesa de acción y acentos menta.
/// Los nombres históricos (copper, lime…) se conservan para no romper pantallas.
abstract final class CraftPalette {
  static const petroleum = Color(0xFF0B2E3A); // azul noche
  static const copper = Color(0xFF00A99D); // turquesa de acción
  static const copperDark = Color(0xFF007C80);
  static const onCopper = Color(0xFFFFFFFF);
  static const lime = Color(0xFFC9F7EE); // menta suave (resaltados)
  static const bone = Color(0xFFF3FAF9); // fondo claro
  static const parchment = Color(0xFFE3F6F3);
  static const sage = Color(0xFFA9D6CF);
  static const ink = Color(0xFF0B2E3A);
  static const quiet = Color(0xFF4F6B72);
  static const line = Color(0xFFCFE5E1);
  static const cream = Color(0xFFFFFFFF);

  // Acentos para promociones y estados.
  static const mint = Color(0xFF7CF0D6);
  static const aqua = Color(0xFF14C9B4);
  static const sun = Color(0xFFFFB547);
  static const coral = Color(0xFFFF7A59);

  // Modo oscuro.
  static const night = Color(0xFF061C23);
  static const nightCard = Color(0xFF0E2C35);
  static const nightLine = Color(0xFF1D4450);
  static const nightText = Color(0xFFE6F5F2);
  static const nightQuiet = Color(0xFF9DBDB8);

  /// Degradado de marca (mismo que el logo).
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft, end: Alignment.bottomRight,
    colors: [aqua, copperDark],
  );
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

/// Colores de superficie que cambian con el modo claro/oscuro.
extension CraftColors on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get craftBackground => isDark ? CraftPalette.night : CraftPalette.bone;
  Color get craftSurface => isDark ? CraftPalette.nightCard : CraftPalette.cream;
  Color get craftText => isDark ? CraftPalette.nightText : CraftPalette.ink;
  Color get craftQuiet => isDark ? CraftPalette.nightQuiet : CraftPalette.quiet;
  Color get craftLine => isDark ? CraftPalette.nightLine : CraftPalette.line;
  Color get craftSoft => isDark ? const Color(0xFF12363F) : CraftPalette.parchment;
}

ThemeData craftcitoTheme() => _theme(Brightness.light);
ThemeData craftcitoDarkTheme() => _theme(Brightness.dark);

ThemeData _theme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final base = ThemeData(useMaterial3: true, brightness: brightness);
  final text = GoogleFonts.manropeTextTheme(base.textTheme);
  final ink = dark ? CraftPalette.nightText : CraftPalette.ink;
  final background = dark ? CraftPalette.night : CraftPalette.bone;
  final surface = dark ? CraftPalette.nightCard : CraftPalette.cream;
  final line = dark ? CraftPalette.nightLine : CraftPalette.line;
  return base.copyWith(
    scaffoldBackgroundColor: background,
    canvasColor: background,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: dark ? CraftPalette.aqua : CraftPalette.petroleum,
      onPrimary: dark ? CraftPalette.night : CraftPalette.cream,
      secondary: CraftPalette.copper,
      onSecondary: CraftPalette.cream,
      tertiary: CraftPalette.sun,
      surface: surface,
      onSurface: ink,
      error: const Color(0xFFD64545),
      onError: Colors.white,
      outline: line,
    ),
    textTheme: text.copyWith(
      displayLarge: CraftType.display(size: 60, color: ink),
      displayMedium: CraftType.display(size: 48, color: ink),
      headlineLarge: CraftType.display(size: 41, color: ink),
      headlineMedium: CraftType.display(size: 32, color: ink),
      headlineSmall: CraftType.display(size: 26, color: ink),
      titleLarge: CraftType.body(size: 19, weight: FontWeight.w800, color: ink),
      titleMedium: CraftType.body(size: 16, weight: FontWeight.w800, color: ink),
      bodyLarge: CraftType.body(size: 16, color: ink),
      bodyMedium: CraftType.body(size: 14, color: ink),
      labelLarge: CraftType.label(size: 13, spacing: 0.1, color: ink),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? CraftPalette.night : CraftPalette.petroleum,
      foregroundColor: CraftPalette.cream,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: dark ? CraftPalette.copperDark : CraftPalette.lime,
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: line),
      ),
    ),
    dividerTheme: DividerThemeData(color: line),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 16),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: CraftPalette.copper, width: 1.8),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: line),
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: dark ? CraftPalette.copper : CraftPalette.petroleum,
        foregroundColor: CraftPalette.cream,
        minimumSize: const Size(50, 48),
        textStyle: CraftType.label(size: 13, color: CraftPalette.cream),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
  );
}

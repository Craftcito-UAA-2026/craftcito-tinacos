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
    Color? color,   // sin color hereda el del tema (claro u oscuro)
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
    Color? color,   // sin color hereda el del tema (claro u oscuro)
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
    Color? color,   // sin color hereda el del tema (claro u oscuro)
    FontWeight weight = FontWeight.w500,
    double height = 1.4,
  }) => GoogleFonts.manrope(
    fontWeight: weight, fontSize: size,
    height: height, color: color,
  );
}

/// Colores SEMÁNTICOS de Craftcito para cada tema (claro y oscuro).
///
/// Es la única fuente de color de las pantallas del cliente: fondo, superficies, texto,
/// bordes, acciones, estados (éxito, advertencia, error), promociones y disponibilidad.
/// Los pares texto/fondo cumplen WCAG AA (4.5:1 texto normal; 3:1 texto grande e íconos),
/// verificado con `textContrastGuideline` en las pruebas de widgets.
@immutable
class CraftColorsTheme extends ThemeExtension<CraftColorsTheme> {
  const CraftColorsTheme({
    required this.background, required this.surface, required this.soft,
    required this.text, required this.quiet, required this.line,
    required this.action, required this.onAction, required this.actionText,
    required this.success, required this.onSuccess, required this.warning, required this.onWarning,
    required this.error, required this.onError, required this.promo, required this.onPromo,
    required this.promoText, required this.stockOk, required this.stockLow, required this.stockOut,
  });

  final Color background, surface, soft, text, quiet, line;
  /// Botón principal (relleno) y su texto; [actionText] es el color de enlaces y acentos de texto.
  final Color action, onAction, actionText;
  final Color success, onSuccess, warning, onWarning, error, onError;
  /// Promociones: fondo de la etiqueta, su texto y el color del precio rebajado.
  final Color promo, onPromo, promoText;
  /// Disponibilidad (siempre acompañada de texto e ícono, nunca solo color).
  final Color stockOk, stockLow, stockOut;

  static const light = CraftColorsTheme(
    background: CraftPalette.bone, surface: CraftPalette.cream, soft: CraftPalette.parchment,
    text: CraftPalette.ink, quiet: CraftPalette.quiet, line: CraftPalette.line,
    action: CraftPalette.petroleum, onAction: CraftPalette.cream, actionText: Color(0xFF00696A),
    success: Color(0xFF1B7F4C), onSuccess: Colors.white, warning: Color(0xFF9A5B00), onWarning: Colors.white,
    error: Color(0xFFB3261E), onError: Colors.white, promo: Color(0xFFC2410C), onPromo: Colors.white,
    promoText: Color(0xFFB3401A), stockOk: Color(0xFF1B7F4C), stockLow: Color(0xFF9A5B00),
    stockOut: Color(0xFFB3261E),
  );

  static const dark = CraftColorsTheme(
    background: CraftPalette.night, surface: CraftPalette.nightCard, soft: Color(0xFF12363F),
    text: CraftPalette.nightText, quiet: CraftPalette.nightQuiet, line: CraftPalette.nightLine,
    action: CraftPalette.aqua, onAction: CraftPalette.night, actionText: CraftPalette.mint,
    success: Color(0xFF5BD69A), onSuccess: CraftPalette.night, warning: CraftPalette.sun,
    onWarning: CraftPalette.night, error: Color(0xFFFF8A80), onError: CraftPalette.night,
    promo: Color(0xFFFF8A65), onPromo: CraftPalette.night, promoText: Color(0xFFFFAB91),
    stockOk: Color(0xFF5BD69A), stockLow: CraftPalette.sun, stockOut: Color(0xFFFF8A80),
  );

  @override
  CraftColorsTheme copyWith() => this;

  @override
  CraftColorsTheme lerp(ThemeExtension<CraftColorsTheme>? other, double t) {
    if (other is! CraftColorsTheme) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return CraftColorsTheme(
      background: c(background, other.background), surface: c(surface, other.surface),
      soft: c(soft, other.soft), text: c(text, other.text), quiet: c(quiet, other.quiet),
      line: c(line, other.line), action: c(action, other.action), onAction: c(onAction, other.onAction),
      actionText: c(actionText, other.actionText), success: c(success, other.success),
      onSuccess: c(onSuccess, other.onSuccess), warning: c(warning, other.warning),
      onWarning: c(onWarning, other.onWarning), error: c(error, other.error), onError: c(onError, other.onError),
      promo: c(promo, other.promo), onPromo: c(onPromo, other.onPromo), promoText: c(promoText, other.promoText),
      stockOk: c(stockOk, other.stockOk), stockLow: c(stockLow, other.stockLow), stockOut: c(stockOut, other.stockOut),
    );
  }
}

/// Acceso corto a los colores semánticos del tema activo.
extension CraftColors on BuildContext {
  CraftColorsTheme get craft => Theme.of(this).extension<CraftColorsTheme>()
      ?? (Theme.of(this).brightness == Brightness.dark ? CraftColorsTheme.dark : CraftColorsTheme.light);
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get craftBackground => craft.background;
  Color get craftSurface => craft.surface;
  Color get craftText => craft.text;
  Color get craftQuiet => craft.quiet;
  Color get craftLine => craft.line;
  Color get craftSoft => craft.soft;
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
  final colors = dark ? CraftColorsTheme.dark : CraftColorsTheme.light;
  return base.copyWith(
    extensions: [colors],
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
      error: colors.error,
      onError: colors.onError,
      outline: line,
      outlineVariant: line,
      surfaceContainerHighest: colors.soft,
      onSurfaceVariant: colors.quiet,
      inverseSurface: dark ? CraftPalette.nightText : CraftPalette.petroleum,
      onInverseSurface: dark ? CraftPalette.night : CraftPalette.cream,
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
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: colors.soft,
      indicatorColor: colors.action,
      selectedIconTheme: IconThemeData(color: colors.onAction),
      unselectedIconTheme: IconThemeData(color: ink),
      selectedLabelTextStyle: CraftType.label(size: 13, spacing: 0.1, color: ink),
      unselectedLabelTextStyle: CraftType.label(size: 13, spacing: 0.1, weight: FontWeight.w600, color: ink),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(style: SegmentedButton.styleFrom(
      backgroundColor: surface, foregroundColor: ink,
      selectedBackgroundColor: colors.action, selectedForegroundColor: colors.onAction,
      side: BorderSide(color: line))),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: line),
      ),
    ),
    dividerTheme: DividerThemeData(color: line),
    iconTheme: IconThemeData(color: ink),
    // Componentes que antes heredaban colores de Material 3 sin ajustar al modo oscuro.
    snackBarTheme: SnackBarThemeData(
      backgroundColor: dark ? CraftPalette.nightText : CraftPalette.petroleum,
      contentTextStyle: CraftType.body(size: 14, color: dark ? CraftPalette.night : CraftPalette.cream),
      actionTextColor: dark ? CraftPalette.copperDark : CraftPalette.mint,
      behavior: SnackBarBehavior.floating,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: CraftType.body(size: 20, weight: FontWeight.w800, color: ink),
      contentTextStyle: CraftType.body(size: 14, color: ink),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface, modalBackgroundColor: surface, surfaceTintColor: Colors.transparent,
      dragHandleColor: colors.quiet),
    popupMenuTheme: PopupMenuThemeData(
      color: surface, surfaceTintColor: Colors.transparent,
      textStyle: CraftType.body(size: 14, color: ink)),
    menuTheme: MenuThemeData(style: MenuStyle(backgroundColor: WidgetStatePropertyAll(surface))),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: dark ? CraftPalette.nightText : CraftPalette.petroleum,
        borderRadius: BorderRadius.circular(8)),
      textStyle: CraftType.body(size: 12, color: dark ? CraftPalette.night : CraftPalette.cream),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surface,
      selectedColor: colors.action,
      labelStyle: CraftType.label(size: 12, spacing: 0.1, color: ink),
      secondaryLabelStyle: CraftType.label(size: 12, spacing: 0.1, color: colors.onAction),
      side: BorderSide(color: line),
      checkmarkColor: colors.onAction,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: colors.action, linearTrackColor: colors.soft, circularTrackColor: colors.soft),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(colors.quiet.withValues(alpha: 0.6)),
      radius: const Radius.circular(8)),
    listTileTheme: ListTileThemeData(textColor: ink, iconColor: colors.quiet),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: colors.actionText)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ink, side: BorderSide(color: line),
        minimumSize: const Size(50, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
    dropdownMenuTheme: DropdownMenuThemeData(
      textStyle: CraftType.body(size: 14, color: ink),
      menuStyle: MenuStyle(backgroundColor: WidgetStatePropertyAll(surface))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      hintStyle: CraftType.body(size: 14, color: colors.quiet),
      labelStyle: CraftType.body(size: 14, color: colors.quiet),
      errorStyle: CraftType.body(size: 12, color: colors.error),
      prefixIconColor: colors.quiet,
      suffixIconColor: colors.quiet,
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
        backgroundColor: colors.action,
        foregroundColor: colors.onAction,
        disabledBackgroundColor: colors.soft,
        disabledForegroundColor: colors.quiet,
        minimumSize: const Size(50, 48),
        textStyle: CraftType.label(size: 13, color: colors.onAction),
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

import 'package:material_ui/material_ui.dart';

/// Version « sobre » : gris très clair, encre, et la couleur seulement sur les classeurs.
abstract final class Sober {
  static const paper = Color(0xFFE9ECEF);
  static const white = Color(0xFFFFFFFF);
  static const pocket = Color(0xFFF3F5F6);
  static const ink = Color(0xFF23282E);
  static const soft = Color(0xFF535B64);
  static const chip = Color(0xFFD6DBE0);
  static const line = Color(0xFFAEB6BE);
  static const hair = Color(0xFFCDD3D9);
  static const basket = Color(0xFFEBD9A8);
  static const alert = Color(0xFF8C3B32);
  static const shelf = Color(0xFF9A8470);

  static const radius = BorderRadius.all(Radius.circular(10));
  static const gutter = 20.0;
}

class BinderColor {
  const new(this.name, this.back, [this.front = Sober.white]);

  final String name;
  final Color back;
  final Color front;
}

const binderColors = [
  BinderColor('Brique', Color(0xFF8C3B32)),
  BinderColor('Sapin', Color(0xFF3F5F57)),
  BinderColor('Ocre', Color(0xFFD0B26A), Sober.ink),
  BinderColor('Prune', Color(0xFF5D5573)),
  BinderColor('Terre', Color(0xFF96573A)),
  BinderColor('Ardoise', Color(0xFF45627F)),
  BinderColor('Nuit', Color(0xFF454063)),
  BinderColor('Écorce', Color(0xFF6E5A4B)),
  BinderColor('Olive', Color(0xFF5E6436)),
  BinderColor('Sable', Color(0xFFCFC3AE), Sober.ink),
];

BinderColor binderColor(int index) => binderColors[index.abs() % binderColors.length];

ThemeData soberTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: Sober.ink,
    onPrimary: Sober.white,
    secondary: Sober.ink,
    onSecondary: Sober.white,
    error: Sober.alert,
    onError: Sober.white,
    surface: Sober.paper,
    onSurface: Sober.ink,
    onSurfaceVariant: Sober.soft,
    surfaceContainerLowest: Sober.white,
    surfaceContainerLow: Sober.white,
    surfaceContainer: Sober.white,
    surfaceContainerHigh: Sober.white,
    surfaceContainerHighest: Sober.chip,
    outline: Sober.line,
    outlineVariant: Sober.hair,
  );
  final base = ThemeData(colorScheme: scheme, fontFamily: 'InstrumentSans', scaffoldBackgroundColor: Sober.paper);
  const shape = RoundedRectangleBorder(borderRadius: Sober.radius);
  const label = TextStyle(fontFamily: 'InstrumentSans', fontSize: 16, fontWeight: FontWeight.w600);
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineLarge: base.textTheme.headlineLarge!.copyWith(fontSize: 32, fontWeight: FontWeight.w700, height: 1.1),
      headlineSmall: base.textTheme.headlineSmall!.copyWith(fontSize: 24, fontWeight: FontWeight.w700, height: 1.15),
      titleMedium: base.textTheme.titleMedium!.copyWith(fontSize: 18, fontWeight: FontWeight.w600, height: 1.2),
      bodyLarge: base.textTheme.bodyLarge!.copyWith(fontSize: 16, height: 1.35, letterSpacing: 0),
      bodyMedium: base.textTheme.bodyMedium!.copyWith(fontSize: 15, height: 1.35, letterSpacing: 0),
      bodySmall: base.textTheme.bodySmall!.copyWith(fontSize: 14, height: 1.3, letterSpacing: 0, color: Sober.soft),
      labelLarge: label,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Sober.paper,
      foregroundColor: Sober.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'InstrumentSans',
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: Sober.ink,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(48, 54), shape: shape, textStyle: label),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 50),
        backgroundColor: Sober.white,
        side: BorderSide.none,
        shape: shape,
        textStyle: label,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), shape: shape, textStyle: label),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Sober.ink,
      foregroundColor: Sober.white,
      elevation: 0,
      highlightElevation: 0,
      shape: shape,
      extendedTextStyle: label,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Sober.white,
      labelStyle: TextStyle(color: Sober.soft),
      hintStyle: TextStyle(color: Sober.soft),
      border: UnderlineInputBorder(borderRadius: Sober.radius, borderSide: BorderSide.none),
      focusedBorder: UnderlineInputBorder(
        borderRadius: Sober.radius,
        borderSide: BorderSide(color: Sober.ink, width: 2),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Sober.paper, showDragHandle: true),
    dialogTheme: const DialogThemeData(backgroundColor: Sober.white, shape: shape),
    dividerTheme: const DividerThemeData(color: Sober.hair, thickness: 1, space: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Sober.ink, linearTrackColor: Sober.hair),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Sober.ink,
      contentTextStyle: TextStyle(fontFamily: 'InstrumentSans', fontSize: 15, color: Sober.white),
      actionTextColor: Sober.basket,
      behavior: SnackBarBehavior.floating,
      shape: shape,
    ),
  );
}

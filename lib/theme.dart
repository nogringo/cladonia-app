import 'package:material_ui/material_ui.dart';

/// The palette of cladonia.net: grey-green podetia on rock, and the red caps of
/// Cladonia cristatella, kept for the one main action of a screen.
class Lichen {
  const Lichen({
    required this.rock,
    required this.lichen,
    required this.lichenDeep,
    required this.moss,
    required this.ink,
    required this.muted,
    required this.soldier,
    required this.onSoldier,
  });

  static const light = Lichen(
    rock: Color(0xFFEEF0EA),
    lichen: Color(0xFFD6DFCE),
    lichenDeep: Color(0xFFA9B8A0),
    moss: Color(0xFF3D5841),
    ink: Color(0xFF1C271F),
    muted: Color(0xFF56655A),
    soldier: Color(0xFFC0262D),
    onSoldier: Color(0xFFFFFFFF),
  );

  static const dark = Lichen(
    rock: Color(0xFF151C17),
    lichen: Color(0xFF232D26),
    lichenDeep: Color(0xFF3B4A40),
    moss: Color(0xFF9FBCA2),
    ink: Color(0xFFE3E8DF),
    muted: Color(0xFFA2B0A5),
    soldier: Color(0xFFEE6A6F),
    onSoldier: Color(0xFF151C17),
  );

  final Color rock;
  final Color lichen;
  final Color lichenDeep;
  final Color moss;
  final Color ink;
  final Color muted;
  final Color soldier;
  final Color onSoldier;

  ColorScheme scheme(Brightness brightness) => ColorScheme(
    brightness: brightness,
    primary: moss,
    onPrimary: rock,
    secondary: muted,
    onSecondary: rock,
    secondaryContainer: lichen,
    onSecondaryContainer: ink,
    tertiary: soldier,
    onTertiary: onSoldier,
    error: soldier,
    onError: onSoldier,
    surface: rock,
    onSurface: ink,
    onSurfaceVariant: muted,
    surfaceContainerLowest: rock,
    surfaceContainerLow: Color.lerp(rock, lichen, 0.3),
    surfaceContainer: Color.lerp(rock, lichen, 0.5),
    surfaceContainerHigh: lichen,
    surfaceContainerHighest: Color.lerp(lichen, lichenDeep, 0.3),
    // lichen-deep is too faint for the border of a field, which needs 3:1.
    outline: muted,
    outlineVariant: lichenDeep,
  );
}

const _font = 'Atkinson Hyperlegible Next';
const mono = 'Atkinson Hyperlegible Mono';

/// The website's buttons: square corners and a bold label.
final _button = ButtonStyle(
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
  ),
  minimumSize: const WidgetStatePropertyAll(Size(64, 44)),
  textStyle: const WidgetStatePropertyAll(
    TextStyle(fontFamily: _font, fontSize: 16, fontWeight: FontWeight.w600),
  ),
);

ThemeData cladoniaTheme(Brightness brightness) {
  final lichen = brightness == Brightness.light ? Lichen.light : Lichen.dark;
  final scheme = lichen.scheme(brightness);
  final base = ThemeData(
    colorScheme: scheme,
    fontFamily: _font,
    scaffoldBackgroundColor: scheme.surface,
  );
  final text = base.textTheme;
  return base.copyWith(
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      bodyLarge: text.bodyLarge?.copyWith(fontSize: 17, height: 1.55),
      bodyMedium: text.bodyMedium?.copyWith(height: 1.5),
    ),
    filledButtonTheme: FilledButtonThemeData(style: _button),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: _button.merge(
        OutlinedButton.styleFrom(
          side: BorderSide(color: scheme.outline, width: 1.5),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: _button),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      scrolledUnderElevation: 0,
      actionsPadding: const EdgeInsetsDirectional.only(end: 8),
    ),
  );
}

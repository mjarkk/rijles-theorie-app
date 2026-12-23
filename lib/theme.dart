import 'package:flutter/material.dart';

/// Colours taken from the Dutch road: signpost blue, priority-sign yellow,
/// asphalt and verge.
class RoadColors extends ThemeExtension<RoadColors> {
  const RoadColors({
    required this.signBlue,
    required this.signBlueEdge,
    required this.yellow,
    required this.yellowEdge,
    required this.asphalt,
    required this.good,
    required this.goodEdge,
    required this.goodSoft,
    required this.goodText,
    required this.bad,
    required this.badEdge,
    required this.badSoft,
    required this.badText,
    required this.card,
    required this.line,
    required this.muted,
    required this.ink,
    required this.selected,
    required this.goodMark,
    required this.badMark,
    required this.selectedMark,
    required this.warn,
    required this.warnSoft,
    required this.warnText,
    required this.control,
  });

  final Color signBlue, signBlueEdge, yellow, yellowEdge, asphalt;
  final Color good, goodEdge, goodSoft, goodText, bad, badEdge, badSoft, badText;
  final Color card, line, muted, ink, selected;

  /// Borders and icons on the soft fills; [good] and [bad] are button faces and
  /// too dark for that at night.
  final Color goodMark, badMark, selectedMark;

  /// Missed, or right after a mistake.
  final Color warn, warnSoft, warnText;

  /// Outline of an input field: 3:1 on [card], which [line] is not.
  final Color control;

  /// Behind every sign, at night too: some signs have black edges.
  static const signPlate = Colors.white;
  static const flame = Color(0xFFF07A13);
  static const onYellow = Color(0xFF1C2321);

  static const light = RoadColors(
    signBlue: Color(0xFF0B57B0),
    signBlueEdge: Color(0xFF083F80),
    yellow: Color(0xFFFFC917),
    yellowEdge: Color(0xFFD79E00),
    asphalt: Color(0xFF4A5058),
    good: Color(0xFF17803F),
    goodEdge: Color(0xFF0F5C2C),
    goodSoft: Color(0xFFDDF3E3),
    goodText: Color(0xFF0F5C2C),
    bad: Color(0xFFC8202B),
    badEdge: Color(0xFF93141D),
    badSoft: Color(0xFFFBE1E2),
    badText: Color(0xFF8F131C),
    card: Colors.white,
    line: Color(0xFFD5DBD3),
    muted: Color(0xFF59625C),
    ink: Color(0xFF1C2321),
    selected: Color(0xFFDFECFB),
    goodMark: Color(0xFF17803F),
    badMark: Color(0xFFC8202B),
    selectedMark: Color(0xFF0B57B0),
    warn: Color(0xFFA86A00),
    warnSoft: Color(0xFFFFF1CC),
    warnText: Color(0xFF6E4600),
    control: Color(0xFF6F7A73),
  );

  static const dark = RoadColors(
    signBlue: Color(0xFF1F6FD0),
    signBlueEdge: Color(0xFF134A8E),
    yellow: Color(0xFFFFC917),
    yellowEdge: Color(0xFFB88700),
    asphalt: Color(0xFF3B424B),
    good: Color(0xFF1B8241),
    goodEdge: Color(0xFF125C2E),
    goodSoft: Color(0xFF15301F),
    goodText: Color(0xFF8CE0A8),
    bad: Color(0xFFD5333D),
    badEdge: Color(0xFF8D1D25),
    badSoft: Color(0xFF3A1A1D),
    badText: Color(0xFFFFB0B4),
    card: Color(0xFF1E2529),
    line: Color(0xFF364047),
    muted: Color(0xFFA3AEB0),
    ink: Color(0xFFECF1EF),
    selected: Color(0xFF17314F),
    goodMark: Color(0xFF35A85F),
    badMark: Color(0xFFF0626B),
    selectedMark: Color(0xFF8DBBF5),
    warn: Color(0xFFE0A526),
    warnSoft: Color(0xFF33280F),
    warnText: Color(0xFFFFD98A),
    control: Color(0xFF7A888F),
  );

  static RoadColors of(BuildContext context) => Theme.of(context).extension<RoadColors>()!;

  @override
  RoadColors copyWith() => this;

  @override
  RoadColors lerp(RoadColors? other, double t) => t < 0.5 || other == null ? this : other;
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final road = dark ? RoadColors.dark : RoadColors.light;
  final base = ThemeData(
    brightness: brightness,
    fontFamily: 'Overpass',
    colorScheme: ColorScheme.fromSeed(seedColor: road.signBlue, brightness: brightness).copyWith(
      primary: dark ? const Color(0xFF8DBBF5) : road.signBlue,
      surface: dark ? const Color(0xFF13181B) : const Color(0xFFF1F5EE),
      onSurface: road.ink,
    ),
    extensions: [road],
  );
  final text = base.textTheme
      .copyWith(
        headlineMedium: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.15),
        titleLarge: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.25),
        titleMedium: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.3),
        bodyLarge: const TextStyle(fontSize: 17, height: 1.4),
        bodyMedium: const TextStyle(fontSize: 15, height: 1.4),
        bodySmall: const TextStyle(fontSize: 13, height: 1.35),
      )
      .apply(fontFamily: 'Overpass', bodyColor: road.ink, displayColor: road.ink);
  const buttonText = TextStyle(fontFamily: 'Overpass', fontSize: 16, fontWeight: FontWeight.w800, height: 1.2);
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return base.copyWith(
    scaffoldBackgroundColor: base.colorScheme.surface,
    textTheme: text,
    dialogTheme: DialogThemeData(
      backgroundColor: road.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: road.line, width: 2),
      ),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyLarge,
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: road.card, surfaceTintColor: Colors.transparent),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: road.signBlue,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 48),
        textStyle: buttonText,
        shape: buttonShape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: road.selectedMark,
        minimumSize: const Size(48, 48),
        textStyle: buttonText,
        shape: buttonShape,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: road.card,
      selectedColor: road.selected,
      checkmarkColor: road.selectedMark,
      labelStyle: TextStyle(fontFamily: 'Overpass', fontSize: 15, fontWeight: FontWeight.w600, color: road.ink),
      side: WidgetStateBorderSide.resolveWith(
        (states) => BorderSide(
          color: states.contains(WidgetState.selected) ? road.selectedMark : road.control,
          width: states.contains(WidgetState.selected) ? 2 : 1,
        ),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: road.card,
      indicatorColor: road.selected,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontFamily: 'Overpass', fontSize: 13, fontWeight: FontWeight.w600, color: road.ink),
      ),
    ),
  );
}

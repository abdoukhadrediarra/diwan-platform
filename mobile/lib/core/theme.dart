import 'package:flutter/material.dart';

/// Default light tokens kept for static fallbacks.
class DiwanColors {
  static const paper = Color(0xFFF3F4F0);
  static const sheet = Color(0xFFFBFCFA);
  static const ink = Color(0xFF15211D);
  static const muted = Color(0xFF5A6862);
  static const emerald = Color(0xFF0F5A44);
  static const emeraldDark = Color(0xFF0A4533);
  static const gold = Color(0xFFA3803A);
  static const stone = Color(0xFFE3E7E0);
  static const rule = Color(0xFFD3D9D2);
  static const rubric = Color(0xFF9B2C2C); // red ink for acrostic letters
}

/// Reader themes matching the web platform (Light, Sepia, Dark, AMOLED).
enum ReaderTheme { light, sepia, dark, amoled }

/// Line height presets for Arabic verses.
enum LineSpacing {
  compact(1.75),
  normal(2.0),
  relaxed(2.45);

  const LineSpacing(this.height);
  final double height;
}

/// Memorization mode for hiding hemistichs during Hifz practice.
enum HifzMode { off, hideSecond, hideAll }

/// Semantic colour palette attached to [ThemeData] via [ThemeExtension].
class DiwanPalette extends ThemeExtension<DiwanPalette> {
  const DiwanPalette({
    required this.paper,
    required this.sheet,
    required this.ink,
    required this.muted,
    required this.emerald,
    required this.emeraldDark,
    required this.gold,
    required this.stone,
    required this.rule,
    required this.rubric,
    required this.transcription,
    required this.inputFill,
    required this.onEmerald,
  });

  final Color paper;
  final Color sheet;
  final Color ink;
  final Color muted;
  final Color emerald;
  final Color emeraldDark;
  final Color gold;
  final Color stone;
  final Color rule;
  final Color rubric;
  final Color transcription;
  final Color inputFill;
  final Color onEmerald;

  static const light = DiwanPalette(
    paper: Color(0xFFF3F4F0),
    sheet: Color(0xFFFBFCFA),
    ink: Color(0xFF15211D),
    muted: Color(0xFF5A6862),
    emerald: Color(0xFF0F5A44),
    emeraldDark: Color(0xFF0A4533),
    gold: Color(0xFFA3803A),
    stone: Color(0xFFE3E7E0),
    rule: Color(0xFFD3D9D2),
    rubric: Color(0xFF9B2C2C),
    transcription: Color(0xFF44524D),
    inputFill: Color(0xFFFFFFFF),
    onEmerald: Color(0xFFFFFFFF),
  );

  static const sepia = DiwanPalette(
    paper: Color(0xFFF7EFE1),
    sheet: Color(0xFFFBF5E9),
    ink: Color(0xFF291D14),
    muted: Color(0xFF6E5946),
    emerald: Color(0xFF155C45),
    emeraldDark: Color(0xFF0F4433),
    gold: Color(0xFF966F28),
    stone: Color(0xFFEBDCC0),
    rule: Color(0xFFDED0B3),
    rubric: Color(0xFFA12B2B),
    transcription: Color(0xFF5B4938),
    inputFill: Color(0xFFFBF5E9),
    onEmerald: Color(0xFFFFFFFF),
  );

  static const dark = DiwanPalette(
    paper: Color(0xFF121815),
    sheet: Color(0xFF17211D),
    ink: Color(0xFFE6EAE7),
    muted: Color(0xFF95A39C),
    emerald: Color(0xFF27AE83),
    emeraldDark: Color(0xFF37C897),
    gold: Color(0xFFD4AF37),
    stone: Color(0xFF1A2420),
    rule: Color(0xFF25342D),
    rubric: Color(0xFFF06A6A),
    transcription: Color(0xFFA8B5AE),
    inputFill: Color(0xFF19241F),
    onEmerald: Color(0xFF0B1914),
  );

  static const amoled = DiwanPalette(
    paper: Color(0xFF000000),
    sheet: Color(0xFF080D0B),
    ink: Color(0xFFEDF1EE),
    muted: Color(0xFF8B9A92),
    emerald: Color(0xFF2EC292),
    emeraldDark: Color(0xFF45D8A8),
    gold: Color(0xFFE0BB4D),
    stone: Color(0xFF0B110E),
    rule: Color(0xFF1D2B24),
    rubric: Color(0xFFF47272),
    transcription: Color(0xFFA5B5AD),
    inputFill: Color(0xFF0A100D),
    onEmerald: Color(0xFF04120C),
  );

  static DiwanPalette forTheme(ReaderTheme theme) {
    switch (theme) {
      case ReaderTheme.light:
        return light;
      case ReaderTheme.sepia:
        return sepia;
      case ReaderTheme.dark:
        return dark;
      case ReaderTheme.amoled:
        return amoled;
    }
  }

  static DiwanPalette of(BuildContext context) =>
      Theme.of(context).extension<DiwanPalette>() ?? light;

  @override
  DiwanPalette copyWith({
    Color? paper,
    Color? sheet,
    Color? ink,
    Color? muted,
    Color? emerald,
    Color? emeraldDark,
    Color? gold,
    Color? stone,
    Color? rule,
    Color? rubric,
    Color? transcription,
    Color? inputFill,
    Color? onEmerald,
  }) {
    return DiwanPalette(
      paper: paper ?? this.paper,
      sheet: sheet ?? this.sheet,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      emerald: emerald ?? this.emerald,
      emeraldDark: emeraldDark ?? this.emeraldDark,
      gold: gold ?? this.gold,
      stone: stone ?? this.stone,
      rule: rule ?? this.rule,
      rubric: rubric ?? this.rubric,
      transcription: transcription ?? this.transcription,
      inputFill: inputFill ?? this.inputFill,
      onEmerald: onEmerald ?? this.onEmerald,
    );
  }

  @override
  DiwanPalette lerp(covariant ThemeExtension<DiwanPalette>? other, double t) {
    if (other is! DiwanPalette) return this;
    return DiwanPalette(
      paper: Color.lerp(paper, other.paper, t)!,
      sheet: Color.lerp(sheet, other.sheet, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      emerald: Color.lerp(emerald, other.emerald, t)!,
      emeraldDark: Color.lerp(emeraldDark, other.emeraldDark, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      stone: Color.lerp(stone, other.stone, t)!,
      rule: Color.lerp(rule, other.rule, t)!,
      rubric: Color.lerp(rubric, other.rubric, t)!,
      transcription: Color.lerp(transcription, other.transcription, t)!,
      inputFill: Color.lerp(inputFill, other.inputFill, t)!,
      onEmerald: Color.lerp(onEmerald, other.onEmerald, t)!,
    );
  }
}

const String arabicFont = 'Amiri';
const String wolofalFont = 'Wolofal'; // the Wolof way of writing, developed for this project
const String textFont = 'SourceSans3';

/// Maps font size levels 1..5 to a multiplier applied to poem/bayt text.
double fontSizeScaleForLevel(int level) {
  const scales = <double>[0.80, 0.90, 1.00, 1.18, 1.38];
  final idx = (level.clamp(1, 5)) - 1;
  return scales[idx];
}

/// The two ways a poem can be shown.
enum ArabicScript {
  classic('Classique', 'عربي', arabicFont, 1.0, 1.0),
  // the Wolofal font is drawn larger and has a narrow space, so its size and spacing are adjusted;
  // v8 lines are 1.40 em tall, so a smaller height factor still keeps lines from touching
  wolofal('Wolofal', 'ولفل', wolofalFont, 1.28, 0.82);

  const ArabicScript(this.label, this.sample, this.family, this.sizeFactor, this.heightFactor);

  final String label;
  final String sample;
  final String family;
  final double sizeFactor;
  final double heightFactor;

  /// Space added between words (in logical pixels) for a given text size.
  double wordSpacing(double size) => this == ArabicScript.wolofal ? size * 0.18 : 0;
}

ThemeData buildDiwanTheme([ReaderTheme readerTheme = ReaderTheme.light]) {
  final palette = DiwanPalette.forTheme(readerTheme);
  final isDark = readerTheme == ReaderTheme.dark || readerTheme == ReaderTheme.amoled;

  final scheme = ColorScheme.fromSeed(
    seedColor: palette.emerald,
    brightness: isDark ? Brightness.dark : Brightness.light,
    primary: palette.emerald,
    onPrimary: palette.onEmerald,
    secondary: palette.gold,
    surface: palette.paper,
    onSurface: palette.ink,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: isDark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: palette.paper,
    fontFamily: textFont,
    extensions: <ThemeExtension<dynamic>>[palette],
    appBarTheme: AppBarTheme(
      backgroundColor: palette.paper,
      foregroundColor: palette.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 1,
      titleTextStyle: TextStyle(
        fontFamily: arabicFont,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: palette.ink,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.sheet,
      surfaceTintColor: Colors.transparent,
      indicatorColor: palette.emerald.withValues(alpha: 0.15),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(color: selected ? palette.emerald : palette.muted);
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: textFont,
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? palette.emerald : palette.muted,
        );
      }),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: palette.inputFill,
      selectedColor: palette.emerald,
      side: BorderSide(color: palette.rule),
      labelStyle: TextStyle(fontFamily: textFont, color: palette.ink),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.sheet,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(fontFamily: arabicFont, fontSize: 22, fontWeight: FontWeight.w700, color: palette.ink),
      contentTextStyle: TextStyle(fontFamily: textFont, fontSize: 15, color: palette.ink),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.sheet,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: isDark ? palette.stone : palette.ink,
      contentTextStyle: TextStyle(fontFamily: textFont, color: isDark ? palette.ink : Colors.white),
    ),
    dividerTheme: DividerThemeData(color: palette.rule, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.emerald,
        foregroundColor: palette.onEmerald,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: const TextStyle(fontFamily: textFont, fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.ink,
        side: BorderSide(color: palette.rule),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.inputFill,
      labelStyle: TextStyle(color: palette.muted),
      hintStyle: TextStyle(color: palette.muted),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: palette.rule)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: palette.rule)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: palette.emerald, width: 2)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? palette.onEmerald : null),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? palette.emerald : null),
    ),
  );
}

/// Text style for Arabic, in the script the reader chose. Amiri and Wolofal are not drawn
/// at the same size, so the size and the line height follow the script.
TextStyle arabicStyle({
  double size = 22,
  FontWeight weight = FontWeight.w400,
  Color color = DiwanColors.ink,
  double height = 1.9,
  ArabicScript script = ArabicScript.classic,
}) {
  return TextStyle(
    fontFamily: script.family,
    fontSize: size * script.sizeFactor,
    fontWeight: weight,
    color: color,
    height: height * script.heightFactor,
    wordSpacing: script.wordSpacing(size * script.sizeFactor),
  );
}

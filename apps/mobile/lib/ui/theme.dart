import 'package:flutter/material.dart';

/// Spectrum's brand: black and bone, light blueprint blue beside grey for
/// lines, labels and times, and one line of brass for codenames and actions.
///
/// Two typefaces, the same as the website at build40for40.com/day21.
/// Newsreader is for headlines only, a few big words at a time. IBM Plex
/// Mono, the case file, is everything else: body, buttons, labels, codenames,
/// times, countdowns and Mum's lines, typed like a transcript.
abstract final class Spectrum {
  static const black = Color(0xFF0B0B0C);
  static const surface = Color(0xFF18181B);
  static const raised = Color(0xFF26262A);
  static const bone = Color(0xFFF1EEE7);
  static const muted = Color(0xFF9C998F);

  /// Light blueprint blue: the second key colour, beside grey. Lines,
  /// labels, times and the ring's ticks.
  static const blue = Color(0xFF8FB0D6);
  static const faint = Color(0x4D8FB0D6);
  static const brass = Color(0xFFC9A55C);
  static const red = Color(0xFFB4483C);

  /// Thin blueprint lines that separate sections, like the website.
  static const rule = Color(0x4D8FB0D6);

  static const serif = 'Newsreader';
  static const mono = 'IBMPlexMono';

  /// Mum talking: typed, like a transcript on the file.
  static const voice = TextStyle(
    fontFamily: mono,
    fontWeight: FontWeight.w500,
    fontSize: 15.5,
    height: 1.45,
    color: bone,
  );

  /// The mission file: small brass mono capitals for codenames and labels.
  static const file = TextStyle(
    fontFamily: mono,
    fontWeight: FontWeight.w500,
    fontSize: 12,
    letterSpacing: 1.2,
    color: brass,
  );

  /// Big mono digits for the ring's countdown.
  static const clock = TextStyle(
    fontFamily: mono,
    fontWeight: FontWeight.w500,
    fontSize: 40,
    letterSpacing: -1,
    color: bone,
  );
}

/// The app's theme. The seed is kept for handlers that come later, but
/// Spectrum's own colours win: every spy handler wears brass.
ThemeData missionTheme([Color seed = Spectrum.brass]) {
  const scheme = ColorScheme.dark(
    primary: Spectrum.brass,
    onPrimary: Spectrum.black,
    secondary: Spectrum.bone,
    onSecondary: Spectrum.black,
    tertiary: Spectrum.blue,
    secondaryContainer: Spectrum.raised,
    onSecondaryContainer: Spectrum.bone,
    surface: Spectrum.black,
    onSurface: Spectrum.bone,
    onSurfaceVariant: Spectrum.muted,
    surfaceContainerLowest: Spectrum.black,
    surfaceContainerLow: Spectrum.surface,
    surfaceContainer: Spectrum.surface,
    surfaceContainerHigh: Spectrum.surface,
    surfaceContainerHighest: Spectrum.raised,
    outline: Spectrum.faint,
    outlineVariant: Spectrum.faint,
    error: Spectrum.red,
    onError: Spectrum.bone,
    errorContainer: Color(0xFF3A1D19),
    onErrorContainer: Spectrum.bone,
  );

  // Headlines in Newsreader; everything else typed in Plex Mono. Only the
  // Medium weight of each is bundled, so every style asks for w500.
  const serif = TextStyle(
    fontFamily: Spectrum.serif,
    fontWeight: FontWeight.w500,
    color: Spectrum.bone,
    letterSpacing: -0.4,
  );
  const sans = TextStyle(
    fontFamily: Spectrum.mono,
    fontWeight: FontWeight.w500,
    color: Spectrum.bone,
  );
  final text = TextTheme(
    displayLarge: serif.copyWith(fontSize: 54, height: 1.05),
    displayMedium: serif.copyWith(fontSize: 44, height: 1.05),
    displaySmall: serif.copyWith(fontSize: 36, height: 1.08),
    headlineLarge: serif.copyWith(fontSize: 32, height: 1.1),
    headlineMedium: serif.copyWith(fontSize: 28, height: 1.12),
    headlineSmall: serif.copyWith(fontSize: 24, height: 1.15),
    titleLarge: sans.copyWith(fontSize: 17),
    titleMedium: sans.copyWith(fontSize: 15),
    titleSmall: sans.copyWith(fontSize: 13.5),
    bodyLarge: sans.copyWith(fontSize: 15, height: 1.55),
    bodyMedium: sans.copyWith(fontSize: 13.5, height: 1.55),
    bodySmall: sans.copyWith(fontSize: 12, color: Spectrum.muted),
    labelLarge: sans.copyWith(fontSize: 14),
    labelMedium: sans.copyWith(fontSize: 12.5),
    labelSmall: sans.copyWith(fontSize: 11),
  );

  const pill = StadiumBorder();
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: Spectrum.mono,
    textTheme: text,
    scaffoldBackgroundColor: Spectrum.black,
    canvasColor: Spectrum.black,
    dividerColor: Spectrum.rule,
    dividerTheme: const DividerThemeData(
      color: Spectrum.rule,
      thickness: 1,
      space: 40,
    ),
    disabledColor: Spectrum.muted.withValues(alpha: 0.6),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      foregroundColor: Spectrum.bone,
      titleTextStyle: text.titleMedium,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        backgroundColor: Spectrum.bone,
        foregroundColor: Spectrum.black,
        disabledBackgroundColor: Spectrum.raised,
        shape: pill,
        textStyle: const TextStyle(
          fontFamily: Spectrum.mono,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        foregroundColor: Spectrum.bone,
        side: const BorderSide(color: Spectrum.faint),
        shape: pill,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: Spectrum.brass),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: Spectrum.bone),
    ),
    cardTheme: const CardThemeData(
      color: Spectrum.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Spectrum.surface,
      side: const BorderSide(color: Spectrum.faint),
      shape: pill,
      labelStyle: text.labelMedium,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Spectrum.surface,
      hintStyle: text.bodyMedium?.copyWith(color: Spectrum.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(26)),
        borderSide: BorderSide.none,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Spectrum.surface,
      titleTextStyle: text.headlineSmall,
      contentTextStyle: text.bodyLarge,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Spectrum.raised,
      contentTextStyle: text.bodyMedium,
      behavior: SnackBarBehavior.floating,
    ),
    listTileTheme: const ListTileThemeData(iconColor: Spectrum.muted),
  );
}

/// The small blue mono label above each block, like a field on a file.
class Label extends StatelessWidget {
  const Label(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text.toUpperCase(),
      style: Spectrum.file.copyWith(color: Spectrum.blue),
    ),
  );
}

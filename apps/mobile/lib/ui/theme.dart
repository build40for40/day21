import 'package:flutter/material.dart';

/// Spectrum's brand: black, bone and one line of brass.
///
/// Three typefaces, each with one job. Newsreader is Mum (headlines upright,
/// her lines italic), Inter is the app, and IBM Plex Mono is the mission file
/// (codenames, times and countdowns). The website at build40for40.com/day21
/// uses the same palette and type.
abstract final class Spectrum {
  static const black = Color(0xFF0B0B0C);
  static const surface = Color(0xFF18181B);
  static const raised = Color(0xFF26262A);
  static const bone = Color(0xFFF1EEE7);
  static const muted = Color(0xFF9C998F);
  static const faint = Color(0x29F1EEE7);
  static const brass = Color(0xFFC9A55C);
  static const red = Color(0xFFB4483C);

  static const serif = 'Newsreader';
  static const sans = 'Inter';
  static const mono = 'IBMPlexMono';

  /// Mum talking: italic serif.
  static const voice = TextStyle(
    fontFamily: serif,
    fontStyle: FontStyle.italic,
    fontWeight: FontWeight.w400,
    fontSize: 19,
    height: 1.35,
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

  const serif = TextStyle(
    fontFamily: Spectrum.serif,
    fontWeight: FontWeight.w500,
    color: Spectrum.bone,
    letterSpacing: -0.3,
  );
  const sans = TextStyle(fontFamily: Spectrum.sans, color: Spectrum.bone);
  final text = TextTheme(
    displayLarge: serif.copyWith(fontSize: 54, height: 1.05),
    displayMedium: serif.copyWith(fontSize: 44, height: 1.05),
    displaySmall: serif.copyWith(fontSize: 36, height: 1.08),
    headlineLarge: serif.copyWith(fontSize: 32, height: 1.1),
    headlineMedium: serif.copyWith(fontSize: 28, height: 1.12),
    headlineSmall: serif.copyWith(fontSize: 24, height: 1.15),
    titleLarge: sans.copyWith(fontSize: 19, fontWeight: FontWeight.w600),
    titleMedium: sans.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
    titleSmall: sans.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
    bodyLarge: sans.copyWith(fontSize: 16, height: 1.45),
    bodyMedium: sans.copyWith(fontSize: 14, height: 1.45),
    bodySmall: sans.copyWith(fontSize: 12.5, color: Spectrum.muted),
    labelLarge: sans.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
    labelMedium: sans.copyWith(fontSize: 13, fontWeight: FontWeight.w500),
    labelSmall: sans.copyWith(fontSize: 11.5, fontWeight: FontWeight.w500),
  );

  const pill = StadiumBorder();
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: Spectrum.sans,
    textTheme: text,
    scaffoldBackgroundColor: Spectrum.black,
    canvasColor: Spectrum.black,
    dividerColor: Spectrum.faint,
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
          fontFamily: Spectrum.sans,
          fontSize: 16,
          fontWeight: FontWeight.w600,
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

/// The small brass mono label above each block, like a field on a file.
class Label extends StatelessWidget {
  const Label(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text.toUpperCase(), style: Spectrum.file),
  );
}

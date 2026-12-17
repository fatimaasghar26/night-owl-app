import 'package:flutter/material.dart';

/// One complete set of app colours. The app has a light and a dark set;
/// [AppColors] always returns colours from the one currently in use.
class Palette {
  final Color cream, beige, khaki, olive, cardHigh, secondary, ink, muted, danger, safe, sosBackground;
  const Palette({
    required this.cream,
    required this.beige,
    required this.khaki,
    required this.olive,
    required this.cardHigh,
    required this.secondary,
    required this.ink,
    required this.muted,
    required this.danger,
    required this.safe,
    required this.sosBackground,
  });

  /// Night Owl palette: warm cream, beige and khaki with deep olive accents.
  ///   #F8F2DC cream · #EBE3C0 beige · #B8B28A khaki · #514A36 olive
  static const light = Palette(
    cream: Color(0xFFF8F2DC),
    beige: Color(0xFFEBE3C0),
    khaki: Color(0xFFB8B28A),
    olive: Color(0xFF514A36),
    cardHigh: Color(0xFFE0D7AE), // slightly deeper beige
    secondary: Color(0xFF8A8460), // deeper khaki, readable on cream
    ink: Color(0xFF2F2A1D), // body text
    muted: Color(0xFF7A7356),
    danger: Color(0xFFB23A2B), // earthy red
    safe: Color(0xFF557A36), // olive green
    sosBackground: Color(0xFFF6E4D6),
  );

  /// Dark version of the same palette: the roles swap, so "cream" becomes the
  /// deep background and "olive" becomes the light accent.
  static const dark = Palette(
    cream: Color(0xFF16140F),
    beige: Color(0xFF24211A),
    khaki: Color(0xFF5E5843),
    olive: Color(0xFFE3D9AE),
    cardHigh: Color(0xFF2F2B21),
    secondary: Color(0xFFB8B28A),
    ink: Color(0xFFEEE8D2),
    muted: Color(0xFFA8A080),
    danger: Color(0xFFE0685A),
    safe: Color(0xFF8DB86A),
    sosBackground: Color(0xFF3A2420),
  );
}

/// App colours by role. These read from the palette chosen in Appearance
/// settings (light or dark), so they are getters rather than constants.
class AppColors {
  AppColors._();

  static Palette _palette = Palette.light;
  static bool get isDark => identical(_palette, Palette.dark);
  static void use(Palette palette) => _palette = palette;

  // Base palette
  static Color get cream => _palette.cream;
  static Color get beige => _palette.beige;
  static Color get khaki => _palette.khaki;
  static Color get olive => _palette.olive;

  // Semantic roles
  static Color get background => cream;
  static Color get card => beige;
  static Color get cardHigh => _palette.cardHigh;
  static Color get primary => olive;
  static Color get onPrimary => cream;
  static Color get secondary => _palette.secondary;
  static Color get ink => _palette.ink;
  static Color get muted => _palette.muted;
  static Color get danger => _palette.danger;
  static Color get safe => _palette.safe;
  static Color get sosBackground => _palette.sosBackground;
}

ThemeData buildTheme() {
  final dark = AppColors.isDark;
  final brightness = dark ? Brightness.dark : Brightness.light;
  // In dark mode the app bar uses a dark surface instead of the (now light) accent.
  final appBarColor = dark ? AppColors.beige : AppColors.primary;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.olive,
    brightness: brightness,
  ).copyWith(
    primary: AppColors.primary,
    onPrimary: AppColors.onPrimary,
    secondary: AppColors.secondary,
    onSecondary: AppColors.cream,
    secondaryContainer: AppColors.khaki,
    onSecondaryContainer: AppColors.ink,
    surface: AppColors.background,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.muted,
    surfaceContainerLowest: AppColors.cream,
    surfaceContainerLow: AppColors.beige,
    surfaceContainer: AppColors.beige,
    surfaceContainerHigh: AppColors.cardHigh,
    surfaceContainerHighest: AppColors.cardHigh,
    outline: AppColors.khaki,
    outlineVariant: AppColors.khaki,
    error: AppColors.danger,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    // Primary colour and scaffold background set globally.
    primaryColor: AppColors.primary,
    scaffoldBackgroundColor: AppColors.background,
    // Global AppBar: olive background with white title text and icons.
    appBarTheme: AppBarTheme(
      backgroundColor: appBarColor,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
      iconTheme: const IconThemeData(color: Colors.white),
      actionsIconTheme: const IconThemeData(color: Colors.white),
    ),
    // Theme-defined text styles, read with Theme.of(context).textTheme.
    textTheme: TextTheme(
      headlineSmall: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppColors.olive),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink),
      bodyLarge: TextStyle(fontSize: 16, height: 1.4, color: AppColors.ink),
      bodyMedium: TextStyle(fontSize: 14, color: AppColors.ink),
      labelSmall: TextStyle(fontSize: 12, color: AppColors.muted),
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    dialogTheme: DialogThemeData(backgroundColor: AppColors.cream),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: AppColors.cream),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.beige,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.olive, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        minimumSize: const Size.fromHeight(52),
        shape: shape,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.olive,
        side: BorderSide(color: AppColors.khaki, width: 1.5),
        minimumSize: const Size.fromHeight(52),
        shape: shape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.olive),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.beige,
      selectedColor: AppColors.khaki,
      side: BorderSide(color: AppColors.khaki),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.beige,
      indicatorColor: AppColors.khaki,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: AppColors.olive,
      unselectedLabelColor: AppColors.muted,
      indicatorColor: AppColors.olive,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.olive,
      foregroundColor: AppColors.cream,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.olive,
      contentTextStyle: TextStyle(color: AppColors.cream),
    ),
  );
}


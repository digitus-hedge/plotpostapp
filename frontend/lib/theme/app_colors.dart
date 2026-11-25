import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _themePreferenceKey = 'plotpost_theme_mode';

/// Signature 120deg Amber to Sunset Orange Gradient (#FFB000 -> #F07818)
const LinearGradient plotPostPrimaryGradient = LinearGradient(
  begin: Alignment(-0.866, -0.5), // ~120 degrees
  end: Alignment(0.866, 0.5),
  colors: [
    Color(0xFFFFB000), // Warm Gold (0%)
    Color(0xFFF07818), // Sunset Orange (100%)
  ],
);

final ValueNotifier<ThemeMode> plotPostThemeMode = ValueNotifier(
  ThemeMode.system,
);

/// Loads the user's saved theme preference before the app is displayed.
Future<void> loadPlotPostThemePreference() async {
  final preferences = await SharedPreferences.getInstance();
  final savedMode = preferences.getString(_themePreferenceKey);

  switch (savedMode) {
    case 'light':
      plotPostThemeMode.value = ThemeMode.light;
      break;
    case 'dark':
      plotPostThemeMode.value = ThemeMode.dark;
      break;
    case 'system':
    default:
      plotPostThemeMode.value = ThemeMode.system;
  }
}

/// Updates the app theme immediately and stores the selection for next launch.
Future<void> setPlotPostThemeMode(ThemeMode mode) async {
  plotPostThemeMode.value = mode;
  final preferences = await SharedPreferences.getInstance();
  final value = switch (mode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };
  await preferences.setString(_themePreferenceKey, value);
}

/// Orange for text and small icons. On white, the brand orange is too faint
/// to read, so light mode uses a deeper shade (both pass the 4.5:1 rule).
Color plotPostTextAccent(BuildContext context, Color fallback) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFF59446)
        : const Color(0xFFC2410C);

/// Text and icons drawn on the orange (buttons, badges): near-black, because
/// white on this orange is too faint to read easily.
const Color plotPostOnAccent = Color(0xFF1A1206);

ThemeData? _cachedLightTheme;
ThemeData? _cachedDarkTheme;

ThemeData buildPlotPostTheme(Brightness brightness) {
  if (brightness == Brightness.dark) {
    return _cachedDarkTheme ??= _createTheme(Brightness.dark);
  } else {
    return _cachedLightTheme ??= _createTheme(Brightness.light);
  }
}

ThemeData _createTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;

  // Amber Gold to Sunset Orange Color Palette (linear-gradient 120deg: #FFB000 -> #F07818)
  const primaryOrange = Color(0xFFF07818); // Sunset Orange
  const secondaryAmber = Color(0xFFFFB000); // Warm Gold
  const accentGold = Color(0xFFD97706); // Deep Amber Accent

  // Dark Mode Surfaces: three neutral shades, so the orange stands out.
  const darkBackground = Color(0xFF0E0E0E); // Screen background
  const darkSurface = Color(0xFF1A1A1A); // Cards, sheets, bars
  const darkCard = Color(0xFF1A1A1A); // Card Background
  const darkField = Color(0xFF242424); // Fields, chips, raised parts
  const darkBorder = Color(0x14FFFFFF); // Borders: white at 8%

  // Light Mode Surfaces (Clean Warm Porcelain)
  const lightBackground = Color(0xFFFAF8F5); // Warm Soft White
  const lightSurface = Color(0xFFFFFFFF); // Pure White Surface
  const lightCard = Color(0xFFFFFFFF); // Pure White Card
  const lightField = Color(0xFFF5F2EC); // Light Input Field
  const lightBorder = Color(0xFFE8E3DA); // Subtle Border

  final scheme = ColorScheme(
    brightness: brightness,
    primary: primaryOrange,
    onPrimary: plotPostOnAccent,
    secondary: secondaryAmber,
    onSecondary: Colors.black,
    tertiary: accentGold,
    onTertiary: Colors.white,
    error: const Color(0xFFEF4444),
    onError: Colors.white,
    surface: dark ? darkSurface : lightSurface,
    onSurface: dark ? const Color(0xFFFAFAFA) : const Color(0xFF1C1917),
    onSurfaceVariant: dark ? const Color(0xFFA3A3A3) : const Color(0xFF6B635C),
    outline: dark ? darkBorder : lightBorder,
    outlineVariant: dark ? const Color(0x14FFFFFF) : const Color(0xFFF0ECE6),
    shadow: const Color(0x1F000000),
    scrim: Colors.black,
    inverseSurface: dark ? const Color(0xFFFAFAFA) : darkSurface,
    onInverseSurface: dark ? darkBackground : const Color(0xFFFAFAFA),
    inversePrimary: primaryOrange,
    surfaceTint: Colors.transparent,
  );

  final bg = dark ? darkBackground : lightBackground;
  final fieldColor = dark ? darkField : lightField;
  final border = dark ? darkBorder : lightBorder;
  final card = dark ? darkCard : lightCard;

  // Base TextTheme using Google Fonts - Inter (Modern, Clean, Attractive Typography)
  final baseTextTheme = dark
      ? Typography.material2021().white
      : Typography.material2021().black;

  final textTheme = GoogleFonts.interTextTheme(baseTextTheme).copyWith(
    displayLarge: GoogleFonts.inter(
      fontSize: 32,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.9,
      color: scheme.onSurface,
    ),
    displayMedium: GoogleFonts.inter(
      fontSize: 28,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.7,
      color: scheme.onSurface,
    ),
    displaySmall: GoogleFonts.inter(
      fontSize: 24,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.5,
      color: scheme.onSurface,
    ),
    headlineLarge: GoogleFonts.inter(
      fontSize: 22,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.4,
      color: scheme.onSurface,
    ),
    headlineMedium: GoogleFonts.inter(
      fontSize: 19,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.3,
      color: scheme.onSurface,
    ),
    headlineSmall: GoogleFonts.inter(
      fontSize: 17,
      fontWeight: FontWeight.w700,
      color: scheme.onSurface,
    ),
    titleLarge: GoogleFonts.inter(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: scheme.onSurface,
    ),
    titleMedium: GoogleFonts.inter(
      fontSize: 14.5,
      fontWeight: FontWeight.w600,
      color: scheme.onSurface,
    ),
    titleSmall: GoogleFonts.inter(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: scheme.onSurfaceVariant,
    ),
    bodyLarge: GoogleFonts.inter(
      fontSize: 15,
      fontWeight: FontWeight.w400,
      height: 1.5,
      color: scheme.onSurface,
    ),
    bodyMedium: GoogleFonts.inter(
      fontSize: 13.5,
      fontWeight: FontWeight.w400,
      height: 1.45,
      color: scheme.onSurface,
    ),
    bodySmall: GoogleFonts.inter(
      fontSize: 12,
      fontWeight: FontWeight.w400,
      height: 1.4,
      color: scheme.onSurfaceVariant,
    ),
    labelLarge: GoogleFonts.inter(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.1,
      color: scheme.onSurface,
    ),
    labelMedium: GoogleFonts.inter(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.2,
      color: scheme.onSurfaceVariant,
    ),
    labelSmall: GoogleFonts.inter(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.3,
      color: scheme.onSurfaceVariant,
    ),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    visualDensity: VisualDensity.standard,
    canvasColor: bg,
    cardColor: card,
    dividerColor: border,
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: GoogleFonts.inter(
        fontSize: 19,
        fontWeight: FontWeight.w800,
        color: scheme.onSurface,
        letterSpacing: -0.3,
      ),
    ),
    iconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 22),
    cardTheme: CardThemeData(
      color: card,
      elevation: dark ? 0 : 1.5,
      shadowColor: dark ? Colors.transparent : const Color(0x0F000000),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: border, width: 1),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: fieldColor,
      hintStyle: GoogleFonts.inter(
        color: scheme.onSurfaceVariant,
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
      ),
      labelStyle: GoogleFonts.inter(
        color: scheme.onSurfaceVariant,
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: border, width: 1),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: border, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.primary, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.error, width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.error, width: 1.8),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        minimumSize: const Size(64, 48),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        textStyle: GoogleFonts.inter(
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
          letterSpacing: -0.1,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 1,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        textStyle: GoogleFonts.inter(
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.primary,
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        side: BorderSide(color: scheme.primary.withValues(alpha: 0.5), width: 1.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: GoogleFonts.inter(
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: scheme.primary,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        textStyle: GoogleFonts.inter(
          fontWeight: FontWeight.w700,
          fontSize: 13.5,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: dark ? darkField : lightField,
      selectedColor: primaryOrange.withValues(alpha: dark ? 0.16 : 0.12),
      disabledColor: dark ? darkSurface : const Color(0xFFF1F5F9),
      side: BorderSide(color: border),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      labelStyle: GoogleFonts.inter(
        color: scheme.onSurface,
        fontWeight: FontWeight.w600,
        fontSize: 12.5,
      ),
      secondaryLabelStyle: GoogleFonts.inter(
        color: scheme.primary,
        fontWeight: FontWeight.w700,
        fontSize: 12.5,
      ),
      shape: const StadiumBorder(),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: dark ? darkSurface : lightSurface,
      selectedItemColor: scheme.primary,
      unselectedItemColor: scheme.onSurfaceVariant,
      selectedLabelStyle: GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelStyle: GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      type: BottomNavigationBarType.fixed,
      elevation: 4,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? darkSurface : lightSurface,
      indicatorColor: primaryOrange.withValues(alpha: dark ? 0.22 : 0.14),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => GoogleFonts.inter(
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          fontSize: 12,
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: dark ? darkSurface : lightSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: dark ? darkSurface : lightSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: GoogleFonts.inter(
        fontSize: 19,
        fontWeight: FontWeight.w800,
        color: scheme.onSurface,
      ),
      contentTextStyle: GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: scheme.onSurfaceVariant,
      ),
    ),
  );
}

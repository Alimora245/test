import 'package:flutter/material.dart';

/// The app's colours: violet, pink and aqua, matching the launcher icon.
class AppColors {
  static const violet = Color(0xFF7C3AED);
  static const pink = Color(0xFFEC4899);
  static const aqua = Color(0xFF2DD4BF);
  static const amber = Color(0xFFF59E0B);

  static const brandGradient = LinearGradient(
    colors: [violet, pink],
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
  );

  /// Page background, with soft glows in the corners.
  static List<Color> background(Brightness b) => b == Brightness.dark
      ? const [Color(0xFF0E0A1F), Color(0xFF1B1036), Color(0xFF0E0A1F)]
      : const [Color(0xFFF7F3FF), Color(0xFFFFF0F8), Color(0xFFF0FBFA)];
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.violet,
    brightness: brightness,
  ).copyWith(
    primary: dark ? const Color(0xFFB794FF) : AppColors.violet,
    secondary: AppColors.pink,
    tertiary: AppColors.aqua,
    surface: dark ? const Color(0xFF181229) : Colors.white,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(18));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: dark ? 0.35 : 0.6),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : null,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? AppColors.pink : null,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dividerTheme: const DividerThemeData(color: Colors.transparent),
  );
}

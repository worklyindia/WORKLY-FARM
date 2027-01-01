import 'package:flutter/material.dart';

/// Workly Mart semantic palette. Keep brand greens consistent across surfaces,
/// controls and status indicators in both brightness modes.
abstract final class WorklyColors {
  static const brand = Color(0xFF176B3A);
  static const brandSoft = Color(0xFF8BCF9D);
  static const lightBackground = Color(0xFFF5F7F3);
  static const darkBackground = Color(0xFF0E1013);
  static const lightSurface = Color(0xFFFFFFFF);
  static const darkSurface = Color(0xFF171D19);
  static const lightSurfaceRaised = Color(0xFFEDF2EC);
  static const darkSurfaceRaised = Color(0xFF222B25);
  static const lightText = Color(0xFF18211B);
  static const lightTextSecondary = Color(0xFF526057);
  static const darkText = Color(0xFFF2F2EF);
  static const darkTextSecondary = Color(0xFFB8C4BA);
  static const lightBorder = Color(0xFF7A8B7D);
  static const darkBorder = Color(0xFF66766A);
  static const lightFocus = Color(0xFF145B32);
  static const darkFocus = Color(0xFF98D7A8);
  static const lightSuccess = Color(0xFF176B3A);
  static const darkSuccess = Color(0xFF98D7A8);
  static const lightWarning = Color(0xFF805000);
  static const darkWarning = Color(0xFFFFD18A);
  static const lightError = Color(0xFFB3261E);
  static const darkError = Color(0xFFFFB4AB);
}


/// Shared corner radii. Use subtle rounding for controls and larger rounding
/// only for distinct grouped surfaces and featured interactive content.
abstract final class WorklyRadius {
  static const double small = 8;
  static const double control = 12;
  static const double card = 16;
  static const double featured = 20;
  static const double image = 12;
}

/// Aspect ratios are defined by the role of the media, not by source shape.
abstract final class WorklyImageRatio {
  static const double feature = 16 / 9;
  static const double thumbnail = 4 / 3;
  static const double avatar = 1;
}

/// Elevation is intentionally restrained; most surfaces rely on contrast,
/// borders and whitespace instead of decorative shadows.
abstract final class WorklyElevation {
  static const double flat = 0;
  static const double raised = 1;
  static const double overlay = 8;
}

abstract final class WorklyTheme {
  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final background = isDark ? WorklyColors.darkBackground : WorklyColors.lightBackground;
    final surface = isDark ? WorklyColors.darkSurface : WorklyColors.lightSurface;
    final raised = isDark ? WorklyColors.darkSurfaceRaised : WorklyColors.lightSurfaceRaised;
    final text = isDark ? WorklyColors.darkText : WorklyColors.lightText;
    final secondaryText = isDark ? WorklyColors.darkTextSecondary : WorklyColors.lightTextSecondary;
    final border = isDark ? WorklyColors.darkBorder : WorklyColors.lightBorder;
    final focus = isDark ? WorklyColors.darkFocus : WorklyColors.lightFocus;
    final brand = isDark ? WorklyColors.darkFocus : WorklyColors.brand;
    final scheme = ColorScheme.fromSeed(
      seedColor: WorklyColors.brand,
      brightness: brightness,
    ).copyWith(
      primary: brand,
      onPrimary: isDark ? WorklyColors.darkBackground : Colors.white,
      secondary: isDark ? WorklyColors.darkSuccess : WorklyColors.brandSoft,
      onSecondary: isDark ? WorklyColors.darkBackground : WorklyColors.lightText,
      surface: surface,
      onSurface: text,
      surfaceContainerHighest: raised,
      onSurfaceVariant: secondaryText,
      outline: border,
      outlineVariant: border.withValues(alpha: .55),
      tertiary: isDark ? WorklyColors.darkWarning : WorklyColors.lightWarning,
      onTertiary: isDark ? WorklyColors.darkBackground : Colors.white,
      error: isDark ? WorklyColors.darkError : WorklyColors.lightError,
      onError: isDark ? WorklyColors.darkBackground : Colors.white,
    );
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(WorklyRadius.control));
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: border, width: 1),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      visualDensity: VisualDensity.standard,
      textTheme: ThemeData(brightness: brightness).textTheme.apply(
        bodyColor: text,
        displayColor: text,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: text,
        elevation: WorklyElevation.flat,
        centerTitle: false,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(WorklyRadius.featured)),
      ),
      dividerTheme: DividerThemeData(color: border.withValues(alpha: .7), thickness: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        labelStyle: TextStyle(color: secondaryText),
        hintStyle: TextStyle(color: secondaryText),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: focus, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20)),
          shape: WidgetStatePropertyAll(shape),
          textStyle: const WidgetStatePropertyAll(TextStyle(fontWeight: FontWeight.w800)),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return scheme.onSurface.withValues(alpha: .12);
            return scheme.primary;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled) ? scheme.onSurface.withValues(alpha: .38) : scheme.onPrimary),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: WorklyElevation.overlay,
        backgroundColor: surface,
        indicatorColor: isDark ? const Color(0xFF294B34) : const Color(0xFFDDF1E1),
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
          color: states.contains(WidgetState.selected) ? scheme.primary : secondaryText,
        )),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: raised,
        contentTextStyle: TextStyle(color: text),
        behavior: SnackBarBehavior.floating,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    );
  }
}

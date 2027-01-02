import 'package:flutter/material.dart';

/// Workly Mart's signature visual system: confident forest green, fresh
/// market-lime accents and warm neutral surfaces. Keep semantic colors shared
/// so customer, seller and admin screens remain visually consistent.
abstract final class WorklyColors {
  static const brand = Color(0xFF146B45);
  static const brandDeep = Color(0xFF0D5134);
  static const brandSoft = Color(0xFFB8E6C9);
  static const accent = Color(0xFFD7F36A);
  static const lightBackground = Color(0xFFF7F8F4);
  static const darkBackground = Color(0xFF101512);
  static const lightSurface = Color(0xFFFFFFFF);
  static const darkSurface = Color(0xFF19211C);
  static const lightSurfaceRaised = Color(0xFFEEF2EC);
  static const darkSurfaceRaised = Color(0xFF242E27);
  static const lightText = Color(0xFF17231B);
  static const lightTextSecondary = Color(0xFF657268);
  static const darkText = Color(0xFFF3F6F1);
  static const darkTextSecondary = Color(0xFFB4C0B6);
  static const lightBorder = Color(0xFFDCE4DB);
  static const darkBorder = Color(0xFF3A493E);
  static const lightFocus = Color(0xFF0D5134);
  static const darkFocus = Color(0xFF9BDDAD);
  static const lightSuccess = Color(0xFF146B45);
  static const darkSuccess = Color(0xFF9BDDAD);
  static const lightWarning = Color(0xFF936000);
  static const darkWarning = Color(0xFFFFD58A);
  static const lightError = Color(0xFFB3261E);
  static const darkError = Color(0xFFFFB4AB);
}

/// Shared corner radii. Stronger rounding is reserved for featured surfaces.
abstract final class WorklyRadius {
  static const double small = 8;
  static const double control = 13;
  static const double card = 18;
  static const double featured = 22;
  static const double image = 14;
}

/// Aspect ratios are defined by the role of the media, not by source shape.
abstract final class WorklyImageRatio {
  static const double feature = 16 / 9;
  static const double thumbnail = 4 / 3;
  static const double avatar = 1;
}

/// Elevation is restrained; separation comes primarily from surface contrast.
abstract final class WorklyElevation {
  static const double flat = 0;
  static const double raised = 1;
  static const double overlay = 6;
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
      onSecondary: isDark ? WorklyColors.darkBackground : WorklyColors.brandDeep,
      surface: surface,
      onSurface: text,
      surfaceContainerHighest: raised,
      onSurfaceVariant: secondaryText,
      outline: border,
      outlineVariant: border.withValues(alpha: .72),
      tertiary: isDark ? WorklyColors.darkWarning : WorklyColors.lightWarning,
      onTertiary: isDark ? WorklyColors.darkBackground : Colors.white,
      error: isDark ? WorklyColors.darkError : WorklyColors.lightError,
      onError: isDark ? WorklyColors.darkBackground : Colors.white,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(WorklyRadius.control),
    );
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(WorklyRadius.control),
      borderSide: BorderSide(color: border, width: 1),
    );
    final baseText = ThemeData(brightness: brightness).textTheme;
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      visualDensity: VisualDensity.standard,
      textTheme: baseText.copyWith(
        headlineSmall: baseText.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.45),
        titleLarge: baseText.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.25),
        titleMedium: baseText.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        bodyLarge: baseText.bodyLarge?.copyWith(height: 1.35),
        bodyMedium: baseText.bodyMedium?.copyWith(height: 1.35),
        labelLarge: baseText.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ).apply(bodyColor: text, displayColor: text),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: text,
        elevation: WorklyElevation.flat,
        centerTitle: false,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(color: text, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -.35),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WorklyRadius.card),
          side: BorderSide(color: border.withValues(alpha: isDark ? .7 : .8), width: .8),
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: secondaryText, size: 22),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        labelStyle: TextStyle(color: secondaryText),
        hintStyle: TextStyle(color: secondaryText),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(WorklyRadius.control),
          borderSide: BorderSide(color: focus, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(WorklyRadius.control),
          borderSide: BorderSide(color: scheme.error, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(WorklyRadius.control),
          borderSide: BorderSide(color: scheme.error, width: 1.8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20)),
          shape: WidgetStatePropertyAll(shape),
          textStyle: const WidgetStatePropertyAll(TextStyle(fontWeight: FontWeight.w800, letterSpacing: .05)),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return scheme.onSurface.withValues(alpha: .12);
            return scheme.primary;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled) ? scheme.onSurface.withValues(alpha: .38) : scheme.onPrimary),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
          shape: WidgetStatePropertyAll(shape),
          side: WidgetStatePropertyAll(BorderSide(color: border)),
          foregroundColor: WidgetStatePropertyAll(text),
          textStyle: const WidgetStatePropertyAll(TextStyle(fontWeight: FontWeight.w700)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        elevation: WorklyElevation.overlay,
        backgroundColor: surface,
        indicatorColor: isDark ? const Color(0xFF294B34) : const Color(0xFFE4F3E7),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          fontSize: 11,
          letterSpacing: .05,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
          color: states.contains(WidgetState.selected) ? scheme.primary : secondaryText,
        )),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: raised,
        contentTextStyle: TextStyle(color: text, fontWeight: FontWeight.w600),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(WorklyRadius.control)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: raised, borderRadius: BorderRadius.circular(8)),
        textStyle: TextStyle(color: text, fontSize: 12),
      ),
    );
  }
}

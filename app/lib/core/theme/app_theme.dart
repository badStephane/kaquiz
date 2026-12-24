import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Light and dark themes of the app. Titles and figures use Space Grotesk,
/// everything else Inter (both bundled, see pubspec.yaml).
abstract final class AppTheme {
  static const titleFont = 'SpaceGrotesk';
  static const textFont = 'Inter';

  static const buttonHeight = 56.0;
  static const _buttonRadius = 18.0;
  static const _fieldRadius = 16.0;
  static const _cardRadius = 24.0;
  static const _sheetRadius = 28.0;

  /// Status bar for a screen of this [brightness]: dark icons on light
  /// screens, light icons on dark ones. Android reads the icon brightness, iOS
  /// the background brightness. Without it, the light icons the splash sets
  /// stay on the light screens after it.
  static SystemUiOverlayStyle statusBarFor(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
      statusBarBrightness: brightness,
    );
  }

  static final ThemeData light = _build(
    const ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.blue,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFE6EBFD),
      onPrimaryContainer: Color(0xFF1F3BB3),
      secondary: AppColors.orange,
      onSecondary: AppColors.ink,
      error: AppColors.lightDanger,
      onError: Colors.white,
      surface: AppColors.lightSurface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.lightMuted,
      surfaceContainer: AppColors.lightSurface,
      surfaceContainerHigh: AppColors.lightSurfaceHigh,
      surfaceContainerHighest: AppColors.lightSurfaceHigh,
      outline: AppColors.lightOutline,
      outlineVariant: AppColors.lightOutline,
      inverseSurface: AppColors.ink,
      onInverseSurface: Colors.white,
    ),
    background: AppColors.paper,
    fieldFill: AppColors.lightSurface,
  );

  static final ThemeData dark = _build(
    const ColorScheme(
      brightness: Brightness.dark,
      primary: AppColors.blue,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFF1E2A5C),
      onPrimaryContainer: Color(0xFFB9C6FF),
      secondary: AppColors.orange,
      onSecondary: AppColors.ink,
      error: AppColors.darkDanger,
      onError: AppColors.ink,
      surface: AppColors.darkSurface,
      onSurface: AppColors.darkText,
      onSurfaceVariant: AppColors.darkMuted,
      surfaceContainer: AppColors.darkSurface,
      surfaceContainerHigh: AppColors.darkSurfaceHigh,
      surfaceContainerHighest: AppColors.darkSurfaceHigh,
      outline: AppColors.darkOutline,
      outlineVariant: AppColors.darkOutline,
      inverseSurface: AppColors.darkSurfaceHigh,
      onInverseSurface: AppColors.darkText,
    ),
    background: AppColors.night,
    fieldFill: AppColors.darkSurface,
  );

  static ThemeData _build(ColorScheme colors, {required Color background, required Color fieldFill}) {
    final text = _textTheme(colors);
    final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(_buttonRadius));
    const buttonSize = Size(64, buttonHeight);
    OutlineInputBorder fieldBorder(Color color, [double width = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(_fieldRadius),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      scaffoldBackgroundColor: background,
      textTheme: text,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonSize,
          shape: buttonShape,
          textStyle: text.labelLarge,
          disabledBackgroundColor: colors.primary.withValues(alpha: 0.6),
          disabledForegroundColor: colors.onPrimary.withValues(alpha: 0.8),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonSize,
          shape: buttonShape,
          textStyle: text.labelLarge,
          foregroundColor: colors.onSurface,
          side: BorderSide(color: colors.outline),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(textStyle: text.labelLarge, foregroundColor: colors.onSurface),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fieldFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        hintStyle: text.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
        border: fieldBorder(colors.outline),
        enabledBorder: fieldBorder(colors.outline),
        focusedBorder: fieldBorder(colors.primary, 2),
        errorBorder: fieldBorder(colors.error, 2),
        focusedErrorBorder: fieldBorder(colors.error, 2),
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(_cardRadius)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        showDragHandle: true,
        dragHandleColor: colors.outline,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(_sheetRadius))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.inverseSurface,
        contentTextStyle: text.titleSmall?.copyWith(color: colors.onInverseSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(_fieldRadius)),
      ),
      dividerTheme: DividerThemeData(color: colors.outline, thickness: 1, space: 1),
    );
  }

  static TextTheme _textTheme(ColorScheme colors) {
    TextStyle title(double size, {double height = 1.15}) => TextStyle(
          fontFamily: titleFont,
          fontSize: size,
          fontWeight: FontWeight.w700,
          height: height,
          letterSpacing: -0.02 * size,
          color: colors.onSurface,
        );
    TextStyle body(double size, FontWeight weight, {Color? color, double letterSpacing = 0}) => TextStyle(
          fontFamily: textFont,
          fontSize: size,
          fontWeight: weight,
          height: 1.4,
          letterSpacing: letterSpacing,
          color: color ?? colors.onSurface,
        );

    return TextTheme(
      displayLarge: title(48),
      displayMedium: title(40),
      displaySmall: title(36),
      headlineLarge: title(32),
      headlineMedium: title(28),
      headlineSmall: title(24),
      titleLarge: title(20, height: 1.25),
      titleMedium: body(17, FontWeight.w600),
      titleSmall: body(15, FontWeight.w600),
      bodyLarge: body(17, FontWeight.w400),
      bodyMedium: body(15, FontWeight.w400),
      bodySmall: body(13, FontWeight.w400, color: colors.onSurfaceVariant),
      labelLarge: body(17, FontWeight.w700),
      labelMedium: body(14, FontWeight.w600),
      labelSmall: body(12, FontWeight.w600, color: colors.onSurfaceVariant, letterSpacing: 0.8),
    );
  }
}

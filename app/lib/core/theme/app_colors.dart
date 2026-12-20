import 'package:material_ui/material_ui.dart';

/// Colours of the kaquiz design. The brand values come from the logo files
/// (assets/brand); the others are read off the mockups.
abstract final class AppColors {
  // Brand
  static const ink = Color(0xFF17181C);
  static const orange = Color(0xFFFF8A4C);
  static const blue = Color(0xFF2B50E5);

  // Light theme
  static const paper = Color(0xFFF3F2EE);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceHigh = Color(0xFFEBEAE5);
  static const lightOutline = Color(0xFFD9D7D0);
  static const lightMuted = Color(0xFF5B5F6B);
  static const lightDanger = Color(0xFFB42318);

  // Dark theme
  static const night = Color(0xFF111216);
  static const darkSurface = Color(0xFF1C1E24);
  static const darkSurfaceHigh = Color(0xFF272A32);
  static const darkOutline = Color(0xFF34373F);
  static const darkText = Color(0xFFF2F3F5);
  static const darkMuted = Color(0xFFA1A5B0);
  static const darkDanger = Color(0xFFF0706A);
}

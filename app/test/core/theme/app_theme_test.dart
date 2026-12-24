import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/theme/app_colors.dart';
import 'package:kaquiz/core/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (name, theme, brightness, background) in [
    ('light', AppTheme.light, Brightness.light, AppColors.paper),
    ('dark', AppTheme.dark, Brightness.dark, AppColors.night),
  ]) {
    group('$name theme', () {
      test('uses the brand colours', () {
        expect(theme.brightness, brightness);
        expect(theme.scaffoldBackgroundColor, background);
        expect(theme.colorScheme.primary, AppColors.blue);
        expect(theme.colorScheme.secondary, AppColors.orange);
      });

      test('sets titles in Space Grotesk and text in Inter', () {
        final text = theme.textTheme;
        for (final style in [text.displayLarge, text.headlineLarge, text.headlineSmall, text.titleLarge]) {
          expect(style?.fontFamily, AppTheme.titleFont);
        }
        for (final style in [text.titleMedium, text.bodyLarge, text.bodyMedium, text.labelLarge]) {
          expect(style?.fontFamily, AppTheme.textFont);
        }
      });

      test('keeps the status bar readable on its background', () {
        final style = AppTheme.statusBarFor(brightness);
        final contrast = brightness == Brightness.light ? Brightness.dark : Brightness.light;
        expect(style.statusBarIconBrightness, contrast); // Android: icon colour
        expect(style.statusBarBrightness, brightness); // iOS: background brightness
        expect(style.statusBarColor, const Color(0x00000000));
      });

      test('gives filled buttons the 56 pt height of the mockups', () {
        final size = theme.filledButtonTheme.style?.minimumSize?.resolve({});
        expect(size?.height, 56);
      });
    });
  }

  test('bundles both font families', () async {
    final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>;
    final families = manifest.map((f) => (f as Map<String, dynamic>)['family']).toList();

    expect(families, containsAll([AppTheme.titleFont, AppTheme.textFont]));
  });
}

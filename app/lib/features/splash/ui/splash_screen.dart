import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';

/// The first screen: the brand on the dark background, whatever the system
/// theme. "Commencer" is disabled while the stored session is checked; with a
/// valid session the app moves past this screen on its own.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key, required this.isCheckingSession, required this.onStart});

  final bool isCheckingSession;
  final VoidCallback onStart;

  static const _tileSize = 112.0;
  static const _symbolSize = 72.0;
  static const _wordmarkWidth = 200.0;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.dark,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Builder(builder: (context) {
          final theme = Theme.of(context);
          return Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: Stack(
              children: [
                const Positioned.fill(child: CustomPaint(painter: _RipplesPainter())),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      children: [
                        const Spacer(flex: 3),
                        const _Brand(tileSize: _tileSize, symbolSize: _symbolSize, wordmarkWidth: _wordmarkWidth),
                        const SizedBox(height: 20),
                        Text(
                          'Vos amis, sur la carte.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: 18,
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
                          ),
                        ),
                        const Spacer(flex: 4),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: isCheckingSession ? null : onStart,
                            child: const Text('Commencer'),
                          ),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          height: 22,
                          child: isCheckingSession
                              ? Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    'Vérification de la session…',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                                    ),
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

/// The app icon tile above the wordmark, read as a single "kaquiz" label.
class _Brand extends StatelessWidget {
  const _Brand({required this.tileSize, required this.symbolSize, required this.wordmarkWidth});

  final double tileSize;
  final double symbolSize;
  final double wordmarkWidth;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'kaquiz',
      header: true,
      child: ExcludeSemantics(
        child: Column(
          children: [
            Container(
              width: tileSize,
              height: tileSize,
              decoration: BoxDecoration(
                color: AppColors.ink,
                borderRadius: BorderRadius.circular(tileSize / 4),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 40, offset: const Offset(0, 16)),
                ],
              ),
              alignment: Alignment.center,
              child: SvgPicture.asset('assets/brand/kaquiz-symbol-white.svg', width: symbolSize, height: symbolSize),
            ),
            const SizedBox(height: 28),
            SvgPicture.asset('assets/brand/kaquiz-wordmark-white.svg', width: wordmarkWidth),
          ],
        ),
      ),
    );
  }
}

/// The concentric circles behind the button, as in the mockup.
class _RipplesPainter extends CustomPainter {
  const _RipplesPainter();

  static const _centerY = 0.84; // fraction of the height
  static const _radii = [0.23, 0.42, 0.58]; // fractions of the width

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = Colors.white.withValues(alpha: 0.12);
    final center = Offset(size.width / 2, size.height * _centerY);
    for (final radius in _radii) {
      canvas.drawCircle(center, size.width * radius, paint);
    }
  }

  @override
  bool shouldRepaint(_RipplesPainter oldDelegate) => false;
}

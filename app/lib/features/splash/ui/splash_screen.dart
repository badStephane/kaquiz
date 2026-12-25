import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import 'splash_intro.dart';

/// The first screen: the brand on the dark background, whatever the system
/// theme. It opens with a radar sweep before the logo lands. "Commencer" is
/// disabled while the stored session is checked; with a valid session the
/// app moves past this screen on its own, once the opening has played.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.isCheckingSession, required this.onStart, this.onIntroDone});

  final bool isCheckingSession;
  final VoidCallback onStart;

  /// Called once, when the opening has played to its end (at once under
  /// "reduce motion").
  final VoidCallback? onIntroDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  static const _tileSize = 112.0;
  static const _symbolSize = 72.0;
  static const _wordmarkWidth = 200.0;

  late final AnimationController _clock = AnimationController(vsync: this, duration: SplashTimeline.duration);
  late final SplashTimeline _timeline = SplashTimeline(_clock);
  bool _hasStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStarted) return;
    _hasStarted = true;
    // "Reduce motion": show the end state at once.
    if (MediaQuery.disableAnimationsOf(context)) {
      _clock.value = 1;
      // Not during this build: the parent changes screen in response.
      WidgetsBinding.instance.addPostFrameCallback((_) => _endIntro());
    } else {
      _clock.forward().whenComplete(_endIntro);
    }
  }

  void _endIntro() {
    if (mounted) widget.onIntroDone?.call();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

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
                Positioned.fill(
                  child: FadeTransition(
                    opacity: _timeline.footer,
                    child: const CustomPaint(painter: _RipplesPainter()),
                  ),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      children: [
                        const Spacer(flex: 3),
                        _Brand(
                          timeline: _timeline,
                          tileSize: _tileSize,
                          symbolSize: _symbolSize,
                          wordmarkWidth: _wordmarkWidth,
                        ),
                        const SizedBox(height: 20),
                        RiseIn(
                          progress: _timeline.tagline,
                          child: Text(
                            'Vos amis, sur la carte.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontSize: 18,
                              color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                        const Spacer(flex: 4),
                        RiseIn(progress: _timeline.footer, child: _footer(theme)),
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

  Widget _footer(ThemeData theme) {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: widget.isCheckingSession ? null : widget.onStart,
            child: const Text('Commencer'),
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 22,
          child: widget.isCheckingSession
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
      ],
    );
  }
}

/// The app icon tile above the wordmark, read as a single "kaquiz" label.
/// The radar is drawn around the tile, beyond its bounds.
class _Brand extends StatelessWidget {
  const _Brand({
    required this.timeline,
    required this.tileSize,
    required this.symbolSize,
    required this.wordmarkWidth,
  });

  /// How far the radar reaches beyond the tile, on each side.
  static const _radarReach = 220.0;

  /// How high above its place the logo starts its descent.
  static const _drop = 56.0;

  final SplashTimeline timeline;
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
            Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: -_radarReach,
                  top: -_radarReach,
                  right: -_radarReach,
                  bottom: -_radarReach,
                  child: CustomPaint(painter: RadarPainter(timeline: timeline, tileSize: tileSize)),
                ),
                AnimatedBuilder(
                  animation: timeline.tile,
                  builder: (context, child) {
                    final t = timeline.tile.value;
                    return Opacity(
                      opacity: timeline.tileFade.value,
                      child: Transform.translate(
                        offset: Offset(0, -_drop * (1 - t)),
                        child: Transform.scale(scale: 1.2 - 0.2 * t, child: child),
                      ),
                    );
                  },
                  child: _tile(),
                ),
              ],
            ),
            const SizedBox(height: 28),
            RiseIn(
              progress: timeline.wordmark,
              child: SvgPicture.asset('assets/brand/kaquiz-wordmark-white.svg', width: wordmarkWidth),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile() {
    return Container(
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

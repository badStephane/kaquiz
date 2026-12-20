import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// The splash's opening, on one 0→1 clock: a radar sweeps and pulses, the
/// logo comes down and settles, then the text and the button appear.
class SplashTimeline {
  SplashTimeline(Animation<double> clock)
      : sweep = _interval(clock, 0.0, 0.5, Curves.easeInOutCubic),
        sweepFade = _interval(clock, 0.4, 0.58, Curves.easeOut),
        tile = _interval(clock, 0.3, 0.62, Curves.easeOutBack),
        tileFade = _interval(clock, 0.3, 0.45, Curves.easeOut),
        landing = _interval(clock, 0.55, 0.85, Curves.easeOutCubic),
        wordmark = _interval(clock, 0.58, 0.8, Curves.easeOutCubic),
        tagline = _interval(clock, 0.68, 0.88, Curves.easeOutCubic),
        footer = _interval(clock, 0.76, 1.0, Curves.easeOutCubic);

  /// How long the whole opening lasts.
  static const duration = Duration(milliseconds: 2200);

  final Animation<double> sweep;
  final Animation<double> sweepFade;
  final Animation<double> tile;
  final Animation<double> tileFade;
  final Animation<double> landing;
  final Animation<double> wordmark;
  final Animation<double> tagline;
  final Animation<double> footer;

  static Animation<double> _interval(Animation<double> clock, double begin, double end, Curve curve) =>
      CurvedAnimation(parent: clock, curve: Interval(begin, end, curve: curve));
}

/// Fades [child] in while sliding it up by [rise] logical pixels.
class RiseIn extends StatelessWidget {
  const RiseIn({super.key, required this.progress, required this.child, this.rise = 16});

  final Animation<double> progress;
  final double rise;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) => Opacity(
        opacity: progress.value.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, rise * (1 - progress.value)), child: child),
      ),
      child: child,
    );
  }
}

/// The radar drawn around the logo tile: a rotating beam, rings spreading
/// out from the centre, and one last ring when the logo lands.
class RadarPainter extends CustomPainter {
  RadarPainter({required this.timeline, required this.tileSize})
      : super(repaint: Listenable.merge([timeline.sweep, timeline.landing]));

  static const _turns = 1.25;
  static const _beamWidth = math.pi / 3;
  static const _ringCount = 3;
  static const _ringStagger = 0.14;
  static const _ringLife = 0.6;

  final SplashTimeline timeline;
  final double tileSize;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final maxRadius = size.shortestSide / 2;
    final sweep = timeline.sweep.value;
    final visibility = 1 - timeline.sweepFade.value;

    if (visibility > 0 && sweep > 0) {
      _paintRings(canvas, centre, maxRadius, sweep, visibility);
      _paintBeam(canvas, centre, maxRadius * 0.9, sweep, visibility);
    }
    _paintLanding(canvas, centre, timeline.landing.value);
  }

  void _paintRings(Canvas canvas, Offset centre, double maxRadius, double sweep, double visibility) {
    for (var i = 0; i < _ringCount; i++) {
      final life = ((sweep - i * _ringStagger) / _ringLife).clamp(0.0, 1.0);
      if (life <= 0 || life >= 1) continue;
      final radius = tileSize / 2 + (maxRadius - tileSize / 2) * Curves.easeOut.transform(life);
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white.withValues(alpha: 0.28 * (1 - life) * visibility),
      );
    }
  }

  void _paintBeam(Canvas canvas, Offset centre, double radius, double sweep, double visibility) {
    final lead = -math.pi / 2 + sweep * _turns * 2 * math.pi;
    final rect = Rect.fromCircle(center: centre, radius: radius);
    final wedge = Path()
      ..moveTo(centre.dx, centre.dy)
      ..arcTo(rect, lead - _beamWidth, _beamWidth, false)
      ..close();
    canvas.drawPath(
      wedge,
      Paint()
        ..shader = SweepGradient(
          endAngle: _beamWidth,
          colors: [
            AppColors.blue.withValues(alpha: 0),
            AppColors.blue.withValues(alpha: 0.45 * visibility),
          ],
          transform: GradientRotation(lead - _beamWidth),
        ).createShader(rect),
    );
    canvas.drawLine(
      centre,
      centre + Offset(math.cos(lead), math.sin(lead)) * radius,
      Paint()
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.5 * visibility),
    );
  }

  void _paintLanding(Canvas canvas, Offset centre, double landing) {
    if (landing <= 0 || landing >= 1) return;
    canvas.drawCircle(
      centre,
      tileSize * (0.6 + landing),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.orange.withValues(alpha: 0.45 * (1 - landing)),
    );
  }

  @override
  bool shouldRepaint(RadarPainter oldDelegate) =>
      oldDelegate.timeline != timeline || oldDelegate.tileSize != tileSize;
}

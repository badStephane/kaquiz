import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';

/// The decorative map on the sign-in screen: a few streets, a park, some
/// water, the user's own dot and three friends around it.
///
/// It is hidden from screen readers: it shows no real data.
class SignInMapIllustration extends StatelessWidget {
  const SignInMapIllustration({super.key});

  static const _aspectRatio = 342 / 300;
  static const _radius = 24.0;
  static const _avatarSize = 52.0;

  static const _friends = [
    _Friend('AD', Offset(0.213, 0.263), 0),
    _Friend('IS', Offset(0.787, 0.223), 1),
    _Friend('MK', Offset(0.769, 0.803), 2),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = _MapPalette.of(Theme.of(context).brightness);
    return ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: _aspectRatio,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_radius),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _MapPainter(palette)),
                  ),
                  for (final friend in _friends)
                    Positioned(
                      left: friend.position.dx * size.width - _avatarSize / 2,
                      top: friend.position.dy * size.height - _avatarSize / 2,
                      child: _Avatar(
                        friend: friend,
                        palette: palette,
                        size: _avatarSize,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Friend {
  const _Friend(this.initials, this.position, this.colorIndex);

  final String initials;
  final Offset position;
  final int colorIndex;
}

class _MapPalette {
  const _MapPalette({
    required this.background,
    required this.road,
    required this.park,
    required this.water,
    required this.avatars,
    required this.avatarText,
  });

  factory _MapPalette.of(Brightness brightness) =>
      brightness == Brightness.dark ? _dark : _light;

  static const _light = _MapPalette(
    background: Color(0xFFE6EBE1),
    road: Color(0xFFFFFFFF),
    park: Color(0xFFD3E5CC),
    water: Color(0xFFCFE0EF),
    avatars: [Color(0xFFFDE0D0), Color(0xFFDDE3FB), Color(0xFFD9EEE6)],
    avatarText: AppColors.ink,
  );

  static const _dark = _MapPalette(
    background: Color(0xFF262A33),
    road: Color(0xFF353A45),
    park: Color(0xFF2A3A2E),
    water: Color(0xFF243246),
    avatars: [Color(0xFF5C3B28), Color(0xFF2E3A7A), Color(0xFF1F4A33)],
    avatarText: Color(0xFFFFFFFF),
  );

  final Color background;
  final Color road;
  final Color park;
  final Color water;
  final List<Color> avatars;
  final Color avatarText;
}

class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.friend,
    required this.palette,
    required this.size,
  });

  static const _border = 4.0;

  final _Friend friend;
  final _MapPalette palette;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: palette.avatars[friend.colorIndex],
        border: Border.all(color: Colors.white, width: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Text(
        friend.initials,
        style: TextStyle(
          fontFamily: AppTheme.titleFont,
          fontWeight: FontWeight.w700,
          fontSize: 16,
          color: palette.avatarText,
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  const _MapPainter(this.palette);

  static const _meRadius = 9.0;
  static const _haloRadius = 0.17;
  static const _dashCount = 36;
  static const _mainRoad = 14.0;
  static const _sideRoad = 8.0;

  final _MapPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    Offset at(double x, double y) => Offset(x * size.width, y * size.height);

    canvas.drawRect(Offset.zero & size, Paint()..color = palette.background);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromPoints(at(0.672, 0.433), at(0.906, 0.667)),
        const Radius.circular(12),
      ),
      Paint()..color = palette.park,
    );

    final water = Path()
      ..moveTo(0, size.height * 0.68)
      ..quadraticBezierTo(
        size.width * 0.16,
        size.height * 0.62,
        size.width * 0.3,
        size.height * 0.78,
      )
      ..quadraticBezierTo(
        size.width * 0.38,
        size.height * 0.9,
        size.width * 0.34,
        size.height,
      )
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(water, Paint()..color = palette.water);

    void road(Offset from, Offset to, double width) => canvas.drawLine(
      from,
      to,
      Paint()
        ..color = palette.road
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
    road(at(-0.1, 0.38), at(1.1, 0.3), _mainRoad);
    road(at(0.58, -0.1), at(0.42, 1.1), _mainRoad);
    road(at(-0.1, 0.92), at(1.1, 0.7), _sideRoad);
    road(at(0.2, -0.1), at(0.12, 0.6), _sideRoad);
    road(at(0.95, 0.1), at(0.62, 1.1), _sideRoad);

    final me = at(0.5, 0.5);
    _drawDashedCircle(canvas, me, size.width * _haloRadius);
    canvas.drawCircle(
      me,
      _meRadius * 2,
      Paint()..color = AppColors.blue.withValues(alpha: 0.18),
    );
    canvas.drawCircle(me, _meRadius + 3, Paint()..color = Colors.white);
    canvas.drawCircle(me, _meRadius, Paint()..color = AppColors.blue);
  }

  void _drawDashedCircle(Canvas canvas, Offset centre, double radius) {
    const sweep = 2 * math.pi / _dashCount;
    final paint = Paint()
      ..color = AppColors.blue.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final rect = Rect.fromCircle(center: centre, radius: radius);
    for (var i = 0; i < _dashCount; i++) {
      canvas.drawArc(rect, i * sweep, sweep / 2, false, paint);
    }
  }

  @override
  bool shouldRepaint(_MapPainter oldDelegate) => oldDelegate.palette != palette;
}

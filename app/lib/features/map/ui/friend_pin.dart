import 'package:material_ui/material_ui.dart';

import '../../../core/format/time_ago.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../friends/models/friend.dart';
import '../../friends/ui/friend_status.dart';

/// A position older than [onlineWindow], or no position at all.
const stalePinColor = Color(0xFFB9BDC7);

/// The colour that marks [friend] on the map and in the strip below it:
/// orange or blue while online, so neighbours differ, grey once stale.
Color pinColorFor(Friend friend, DateTime now) {
  if (!isOnline(friend, now)) return stalePinColor;
  return friend.id.isEven ? AppColors.orange : AppColors.blue;
}

/// A friend on the map: their picture in a pin, and "Awa · 5 s" below.
///
/// The pin's tip is at the centre of the widget, so a marker of
/// [width] × [height] centred on the position puts the tip on it.
class FriendPin extends StatelessWidget {
  const FriendPin({super.key, required this.friend, required this.now, required this.onTap});

  static const width = 140.0;
  static const height = 2 * (_headSize + _tipHeight);

  static const _headSize = 56.0;
  static const _ring = 4.0;
  static const _tipHeight = 10.0;

  final Friend friend;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final location = friend.location;
    if (location == null) return const SizedBox.shrink();
    final color = pinColorFor(friend, now);
    final ago = shortTimeAgo(location.recordedAt, now);
    return Semantics(
      button: true,
      label: '${friend.displayName}, position reçue il y a $ago',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          children: [
            Container(
              width: _headSize,
              height: _headSize,
              padding: const EdgeInsets.all(_ring),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 3))],
              ),
              child: UserAvatar(name: friend.name, avatarUrl: friend.avatar, size: _headSize - 2 * _ring),
            ),
            CustomPaint(size: const Size(18, _tipHeight), painter: _TipPainter(color)),
            const SizedBox(height: 4),
            _Label(text: '${firstNameOf(friend)} · $ago'),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(12)),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
      ),
    );
  }
}

/// The point under the pin's head.
class _TipPainter extends CustomPainter {
  const _TipPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TipPainter old) => old.color != color;
}

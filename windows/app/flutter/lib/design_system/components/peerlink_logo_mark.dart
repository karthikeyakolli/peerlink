import 'package:flutter/material.dart';

/// Geometric vector brand mark for PeerLink: interlocking peer nodes forming
/// a stylized "P" inside a circular cobalt badge.
class PeerLinkLogoMark extends StatelessWidget {
  final double size;
  final Color backgroundColor;
  final Color foregroundColor;

  const PeerLinkLogoMark({
    super.key,
    this.size = 36,
    this.backgroundColor = const Color(0xFF2B66BD),
    this.foregroundColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'PeerLink',
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: backgroundColor,
          shape: BoxShape.circle,
          border: Border.all(
            color: const Color(0x28FFFFFF),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: backgroundColor.withValues(alpha: 0.28),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: CustomPaint(
          painter: _PeerLinkMarkPainter(color: foregroundColor),
        ),
      ),
    );
  }
}

class _PeerLinkMarkPainter extends CustomPainter {
  final Color color;

  const _PeerLinkMarkPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.115
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Subtle secondary accent ring for depth
    final ringPaint = Paint()
      ..color = color.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.04;
    canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.41, ringPaint);

    // Stylized geometric "P" stem + loop bridging two peer nodes
    final path = Path()
      ..moveTo(w * 0.35, h * 0.72)
      ..lineTo(w * 0.35, h * 0.31)
      ..lineTo(w * 0.54, h * 0.31)
      ..arcToPoint(
        Offset(w * 0.54, h * 0.54),
        radius: Radius.circular(w * 0.115),
        clockwise: true,
      )
      ..lineTo(w * 0.45, h * 0.54);

    canvas.drawPath(path, strokePaint);

    // Lower-left peer node (origin)
    canvas.drawCircle(Offset(w * 0.35, h * 0.72), w * 0.075, fillPaint);

    // Upper-right peer node (connected peer)
    final accentNode = Paint()
      ..color = const Color(0xFFBFDBFE)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(w * 0.67, h * 0.425), w * 0.072, accentNode);
    canvas.drawCircle(Offset(w * 0.67, h * 0.425), w * 0.032, fillPaint);
  }

  @override
  bool shouldRepaint(covariant _PeerLinkMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}

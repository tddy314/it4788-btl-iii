import 'package:flutter/material.dart';

/// Rounded conversation bubble, shared by post and reply actions.
class PostCommentIcon extends StatelessWidget {
  const PostCommentIcon({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _BubblePainter(
          IconTheme.of(context).color ??
              Theme.of(context).colorScheme.onSurface,
        ),
      ),
    ),
  );
}

class _BubblePainter extends CustomPainter {
  const _BubblePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final outline = Path()
      ..moveTo(20.5, 11.7)
      ..cubicTo(20.5, 16.4, 16.7, 20.1, 12, 20.1)
      ..cubicTo(10.5, 20.1, 9.1, 19.8, 7.9, 19.1)
      ..lineTo(3.5, 20.5)
      ..lineTo(4.9, 16.2)
      ..cubicTo(4, 14.9, 3.5, 13.4, 3.5, 11.7)
      ..cubicTo(3.5, 7.1, 7.3, 3.5, 12, 3.5)
      ..cubicTo(16.7, 3.5, 20.5, 7.1, 20.5, 11.7)
      ..close();
    canvas.drawPath(
      outline,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BubblePainter oldDelegate) => color != oldDelegate.color;
}

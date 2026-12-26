import 'package:material_ui/material_ui.dart';

/// The drawn digits share a fixed advance, even when the system font changes.
/// Keep a single localized text run for selection and assistive technology;
/// individual digits and separators are presentation only.
class ShelfAmount extends StatelessWidget {
  const ShelfAmount({super.key, required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final resolved = DefaultTextStyle.of(context).style.merge(style);
    final em = MediaQuery.textScalerOf(context).scale(resolved.fontSize!);
    return Stack(
      children: [
        ExcludeSemantics(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final char in text.split(''))
                if (int.tryParse(char) case final digit?)
                  CustomPaint(
                    size: Size(em * .68, em * (resolved.height ?? 1.05)),
                    painter: _FigurePainter(
                      digit,
                      resolved.color ?? Colors.black,
                      em,
                    ),
                  )
                else
                  Text(char, style: resolved),
            ],
          ),
        ),
        Positioned.fill(
          child: Opacity(
            opacity: 0,
            alwaysIncludeSemantics: true,
            child: Text(text, style: resolved),
          ),
        ),
      ],
    );
  }
}

class _FigurePainter extends CustomPainter {
  const _FigurePainter(this.digit, this.color, this.em);

  final int digit;
  final Color color;
  final double em;

  @override
  void paint(Canvas canvas, Size size) {
    paintShelfDigit(canvas, digit, color, em, size.center(Offset.zero));
  }

  @override
  bool shouldRepaint(_FigurePainter old) =>
      old.digit != digit || old.color != color || old.em != em;
}

/// Shared with the calendar, whose paper objects have a thicker print.
void paintShelfDigit(
  Canvas canvas,
  int digit,
  Color color,
  double em,
  Offset center, {
  double strokeWidth = 3,
}) {
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(em * .68 / 21, em * .88 / 27);
  canvas.translate(-9.5, -13.5);
  canvas.drawPath(
    _digits[digit],
    Paint()
      ..style = PaintingStyle.stroke
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );
  canvas.restore();
}

// Original 21 × 27 view boxes, starting at (-1, 0).
final _digits = <Path>[
  Path()
    ..moveTo(9, 2)
    ..quadraticBezierTo(2, 2, 2, 10)
    ..lineTo(2, 16)
    ..quadraticBezierTo(2, 24, 9, 24)
    ..quadraticBezierTo(16, 24, 16, 16)
    ..lineTo(16, 10)
    ..quadraticBezierTo(16, 2, 9, 2)
    ..close(),
  Path()
    ..moveTo(3, 7)
    ..lineTo(10, 2)
    ..lineTo(10, 24)
    ..moveTo(4, 24)
    ..lineTo(16, 24),
  Path()
    ..moveTo(2, 8)
    ..cubicTo(2, 0, 16, 0, 16, 8)
    ..cubicTo(16, 14, 2, 16, 2, 24)
    ..lineTo(16, 24),
  Path()
    ..moveTo(2, 2)
    ..lineTo(15, 2)
    ..lineTo(7, 12)
    ..lineTo(10, 12)
    ..cubicTo(19, 12, 18, 24, 9, 24)
    ..quadraticBezierTo(4, 24, 2, 20),
  Path()
    ..moveTo(10, 2)
    ..lineTo(1, 17)
    ..lineTo(17, 17)
    ..moveTo(13, 10)
    ..lineTo(13, 24),
  Path()
    ..moveTo(15, 2)
    ..lineTo(4, 2)
    ..lineTo(3, 12)
    ..cubicTo(9, 9, 16, 11, 16, 17)
    ..cubicTo(16, 25, 6, 26, 2, 21),
  Path()
    ..moveTo(13, 2)
    ..cubicTo(7, 3, 2, 10, 2, 17)
    ..cubicTo(2, 26, 16, 27, 16, 17)
    ..cubicTo(16, 8, 3, 9, 2, 17),
  Path()
    ..moveTo(2, 2)
    ..lineTo(16, 2)
    ..lineTo(6, 24),
  Path()
    ..moveTo(9, 12)
    ..cubicTo(0, 12, 0, 2, 9, 2)
    ..cubicTo(18, 2, 18, 12, 9, 12)
    ..cubicTo(-1, 12, -1, 24, 9, 24)
    ..cubicTo(19, 24, 19, 12, 9, 12),
  Path()
    ..moveTo(5, 24)
    ..cubicTo(11, 23, 16, 16, 16, 9)
    ..cubicTo(16, 0, 2, -1, 2, 9)
    ..cubicTo(2, 18, 15, 17, 16, 9),
];

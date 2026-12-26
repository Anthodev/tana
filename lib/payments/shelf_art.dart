part of 'payments_home.dart';

enum _Glyph { mark, settings }

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color);
  final _Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final mark = glyph == _Glyph.mark;
    canvas.scale(size.width / (mark ? 32 : 24));
    final path = mark
        ? (Path()
            ..moveTo(3, 13)
            ..lineTo(29, 13)
            ..moveTo(3, 26)
            ..lineTo(29, 26)
            ..moveTo(6, 13)
            ..lineTo(6, 9)
            ..arcToPoint(const Offset(14, 9), radius: const Radius.circular(4))
            ..lineTo(14, 13)
            ..moveTo(20, 13)
            ..lineTo(20, 6)
            ..lineTo(26, 6)
            ..lineTo(26, 13)
            ..moveTo(8, 20)
            ..lineTo(16, 20)
            ..lineTo(16, 26)
            ..moveTo(20, 26)
            ..lineTo(20, 24)
            ..arcToPoint(const Offset(26, 24), radius: const Radius.circular(3))
            ..lineTo(26, 26))
        : (Path()
            ..moveTo(3, 7)
            ..lineTo(6, 7)
            ..moveTo(10, 7)
            ..lineTo(21, 7)
            ..moveTo(3, 17)
            ..lineTo(14, 17)
            ..moveTo(18, 17)
            ..lineTo(21, 17)
            ..addOval(const Rect.fromLTWH(6, 5, 4, 4))
            ..addOval(const Rect.fromLTWH(14, 15, 4, 4)));
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = mark ? 2.8 : 1.8
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      glyph != old.glyph || color != old.color;
}

class _BoardPainter extends CustomPainter {
  const _BoardPainter(this.colors);
  final HaloColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final board = Path()
      ..moveTo(0, h)
      ..lineTo(.02 * w, h - 7)
      ..lineTo(.98 * w, h - 7)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(board, Paint()..color = colors.plank);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, h - 1, w, 3),
        const Radius.circular(6),
      ),
      Paint()..color = colors.depth,
    );
  }

  @override
  bool shouldRepaint(_BoardPainter old) => colors != old.colors;
}

class _ObjectPainter extends CustomPainter {
  const _ObjectPainter(this.type, this.day);
  final _EntryType type;
  final int day;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2 - 22, size.height / 2 - 22);
    final paint = Paint();
    void rect(double x, double y, double w, double h, Color fill) =>
        canvas.drawRect(Rect.fromLTWH(x, y, w, h), paint..color = fill);
    var center = const Offset(22, 24.5);
    switch (type) {
      case _EntryType.preorder:
        rect(5, 12, 34, 28, const Color(0xffff9786));
        rect(3, 7, 38, 9, const Color(0xffeb725f));
        final ribbon = Path()
          ..moveTo(18, 7)
          ..lineTo(26, 7)
          ..lineTo(26, 17)
          ..lineTo(22, 15)
          ..lineTo(18, 17)
          ..close();
        canvas.drawPath(ribbon, paint..color = const Color(0xff813746));
        center = const Offset(22, 27);
      case _EntryType.subscription:
        rect(9, 4, 31, 31, const Color(0xff4879aa));
        rect(7, 7, 30, 30, const Color(0xffe1efff));
        rect(4, 10, 32, 30, const Color(0xff93c5fb));
        rect(4, 10, 5, 30, const Color(0xff497bac));
        center = const Offset(24, 24.5);
      case _EntryType.payment:
        final paper = Path()
          ..moveTo(5, 5)
          ..lineTo(39, 5)
          ..lineTo(39, 40)
          ..lineTo(35, 37)
          ..lineTo(31, 40)
          ..lineTo(26, 37)
          ..lineTo(22, 40)
          ..lineTo(18, 37)
          ..lineTo(13, 40)
          ..lineTo(9, 37)
          ..lineTo(5, 40)
          ..close();
        canvas.drawPath(paper, paint..color = const Color(0xffffb571));
        rect(11, 10, 22, 2, const Color(0xff98431d));
    }
    const ink = Color(0xff142e49);
    if (day >= 10) {
      paintShelfDigit(
        canvas,
        day ~/ 10,
        ink,
        16,
        center.translate(-5.44, 0),
        strokeWidth: 3.3,
      );
      center = center.translate(5.44, 0);
    }
    paintShelfDigit(canvas, day % 10, ink, 16, center, strokeWidth: 3.3);
  }

  @override
  bool shouldRepaint(_ObjectPainter old) => type != old.type || day != old.day;
}

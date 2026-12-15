import 'package:flutter/material.dart';

enum OriaGlyph {
  home,
  month,
  cards,
  reserve,
  analysis,
  settings,
  income,
  expense,
  paid,
  balance,
  bill,
  vehicle
}

/// Pictograms on a 24-unit grid. Labels are provided by the surrounding control.
class OriaIcon extends StatelessWidget {
  const OriaIcon(this.glyph, {super.key, this.color, this.size});
  final OriaGlyph glyph;
  final Color? color;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final side = size ?? theme.size ?? 24;
    return Center(
        widthFactor: 1,
        heightFactor: 1,
        child: SizedBox.square(
          dimension: side,
          child: CustomPaint(
              painter: _GlyphPainter(
                  glyph,
                  color ??
                      theme.color ??
                      Theme.of(context).colorScheme.onSurface)),
        ));
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.ink);
  final OriaGlyph glyph;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final solid = Paint()..color = ink;
    void line(double x, double y, double x2, double y2) =>
        canvas.drawLine(Offset(x, y), Offset(x2, y2), stroke);
    void path(Path path) => canvas.drawPath(path, stroke);
    void plate(
            double left, double top, double right, double bottom, double radius,
            {bool filled = false}) =>
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTRB(left, top, right, bottom),
                Radius.circular(radius)),
            filled ? solid : stroke);

    switch (glyph) {
      case OriaGlyph.home:
        // A shared roof and an arched entrance cut into the right bay.
        path(Path()
          ..moveTo(2, 10.5)
          ..lineTo(11, 3.5)
          ..quadraticBezierTo(12, 2.7, 13, 3.5)
          ..lineTo(22, 10.5));
        path(Path()
          ..moveTo(5, 10)
          ..lineTo(5, 20)
          ..lineTo(12, 20)
          ..lineTo(12, 15)
          ..cubicTo(12, 11.5, 17, 11.5, 17, 15)
          ..lineTo(17, 20)
          ..lineTo(19.5, 20)
          ..lineTo(19.5, 10));
      case OriaGlyph.month:
        // A desk calendar with the lower corner folded back.
        path(Path()
          ..moveTo(4, 6)
          ..lineTo(20, 6)
          ..lineTo(20, 15)
          ..lineTo(15, 20.5)
          ..lineTo(4, 20.5)
          ..close());
        line(4, 10, 20, 10);
        line(8, 3, 8, 7);
        line(16, 3, 16, 7);
        path(Path()
          ..moveTo(15, 20)
          ..lineTo(15, 15)
          ..lineTo(20, 15));
        plate(7, 13, 10.5, 16.5, 0.6, filled: true);
      case OriaGlyph.cards:
        path(Path()
          ..moveTo(3, 8)
          ..lineTo(3, 6)
          ..quadraticBezierTo(3, 5, 4, 4.8)
          ..lineTo(17, 2.8)
          ..quadraticBezierTo(18, 2.6, 18.4, 4.8));
        plate(3, 8, 21.5, 20, 2.3);
        plate(6, 11, 10.4, 14.3, 0.8, filled: true);
        line(14, 16.7, 18.3, 16.7);
      case OriaGlyph.reserve:
        // A coin jar with a short fill line.
        plate(6, 3, 18, 6.5, 1);
        path(Path()
          ..moveTo(8, 7)
          ..lineTo(8, 8.5)
          ..quadraticBezierTo(4.8, 10, 4.8, 13)
          ..lineTo(4.8, 17.5)
          ..quadraticBezierTo(4.8, 21, 8.4, 21)
          ..lineTo(15.6, 21)
          ..quadraticBezierTo(19.2, 21, 19.2, 17.5)
          ..lineTo(19.2, 13)
          ..quadraticBezierTo(19.2, 10, 16, 8.5)
          ..lineTo(16, 7));
        line(8, 17.4, 13.5, 17.4);
        line(11, 14.2, 16, 14.2);
      case OriaGlyph.analysis:
        // Monthly bars and a trend ending at a hollow data point.
        line(3.8, 20.2, 20.2, 20.2);
        line(6.5, 20.2, 6.5, 15.5);
        line(12, 20.2, 12, 12.5);
        line(17.5, 20.2, 17.5, 13.8);
        path(Path()
          ..moveTo(4.2, 11.6)
          ..lineTo(9.1, 7.6)
          ..lineTo(13.3, 9.3)
          ..lineTo(18.2, 5.8));
        canvas.drawCircle(const Offset(19.8, 4.7), 1.9, stroke);
      case OriaGlyph.settings:
        line(6, 3.5, 6, 11);
        line(6, 16, 6, 20.5);
        plate(3.5, 11, 8.5, 16, 1.4, filled: true);
        line(12, 3.5, 12, 6.5);
        line(12, 11.5, 12, 20.5);
        plate(9.5, 6.5, 14.5, 11.5, 1.4);
        line(18, 3.5, 18, 13);
        line(18, 18, 18, 20.5);
        plate(15.5, 13, 20.5, 18, 1.4);
      case OriaGlyph.income:
      case OriaGlyph.expense:
        // The same pocket receives or releases money.
        path(Path()
          ..moveTo(3, 13)
          ..lineTo(3, 18)
          ..quadraticBezierTo(3, 20, 5, 20)
          ..lineTo(19, 20)
          ..quadraticBezierTo(21, 20, 21, 18)
          ..lineTo(21, 13));
        if (glyph == OriaGlyph.income) {
          line(16.5, 3.5, 9, 13);
          path(Path()
            ..moveTo(8.7, 7.6)
            ..lineTo(9, 13)
            ..lineTo(14.4, 12));
        } else {
          line(8, 14, 16, 4);
          path(Path()
            ..moveTo(10.6, 5)
            ..lineTo(16, 4)
            ..lineTo(16.4, 9.5));
        }
      case OriaGlyph.paid:
      case OriaGlyph.bill:
        path(Path()
          ..moveTo(5, 3.5)
          ..lineTo(19, 3.5)
          ..lineTo(19, 21)
          ..lineTo(15.5, 18.8)
          ..lineTo(12, 21)
          ..lineTo(8.5, 18.8)
          ..lineTo(5, 21)
          ..close());
        if (glyph == OriaGlyph.paid) {
          path(Path()
            ..moveTo(8, 11)
            ..lineTo(10.8, 13.8)
            ..lineTo(16, 8));
        } else {
          line(8.5, 8, 15.5, 8);
          line(8.5, 12, 13, 12);
        }
      case OriaGlyph.balance:
        line(3, 12, 21, 7);
        line(9, 19.5, 15.5, 19.5);
        path(Path()
          ..moveTo(12, 10)
          ..lineTo(8, 19.5)
          ..lineTo(16.5, 19.5)
          ..close());
        canvas.drawCircle(const Offset(6, 8), 2.1, solid);
      case OriaGlyph.vehicle:
        plate(3, 10, 21, 17, 2);
        path(Path()
          ..moveTo(5, 10)
          ..lineTo(8, 5.6)
          ..lineTo(16.2, 5.6)
          ..lineTo(19, 10));
        line(6, 17.5, 6, 19);
        line(18, 17.5, 18, 19);
        line(6, 13.4, 8, 13.4);
        line(16, 13.4, 18, 13.4);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.glyph != glyph || old.ink != ink;
}

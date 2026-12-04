import 'package:flutter/material.dart';

enum CardArtwork {
  plum(Color(0xff482369), Color(0xffae7ddd)),
  tide(Color(0xff00505e), Color(0xff59d4cc)),
  mosaic(Color(0xff143b69), Color(0xff60c8e4)),
  sunset(Color(0xff8f3a20), Color(0xffffac61)),
  slate(Color(0xff344554), Color(0xffa0b4bf));

  const CardArtwork(this.base, this.detail);
  final Color base;
  final Color detail;

  static CardArtwork resolve(String issuer, String name) {
    final source = (issuer.trim().isEmpty ? name : issuer).toLowerCase();
    if (RegExp(r'\bnubank\b').hasMatch(source)) return plum;
    if (RegExp(r'\bneon\b').hasMatch(source)) return tide;
    if (RegExp(r'\bmercado[\s-]*pago\b').hasMatch(source)) return mosaic;
    if (RegExp(r'\binter\b').hasMatch(source)) return sunset;
    return slate;
  }
}

/// Original illustrations. The adjacent text identifies the card to readers.
class CardMiniature extends StatelessWidget {
  const CardMiniature(this.art, {super.key});
  final CardArtwork art;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: CustomPaint(
                size: const Size(60, 40), painter: _CardPainter(art))),
      );
}

class _CardPainter extends CustomPainter {
  const _CardPainter(this.art);
  final CardArtwork art;

  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.scale(size.width / 60, size.height / 40);
    c.drawRect(const Rect.fromLTWH(0, 0, 60, 40), Paint()..color = art.base);
    final line = Paint()
      ..color = art.detail
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final fill = Paint()..color = art.detail;
    switch (art) {
      case CardArtwork.plum:
        for (final r in [10.0, 17.0, 24.0, 31.0]) {
          c.drawOval(
              Rect.fromCenter(
                  center: const Offset(59, 38),
                  width: r * 1.6,
                  height: r * 2.7),
              line);
        }
      case CardArtwork.tide:
        for (final y in [4.0, 11.0, 18.0, 25.0]) {
          c.drawPath(
              Path()
                ..moveTo(23, 40 + y)
                ..cubicTo(42, 36 + y, 35, -6 + y, 62, -3 + y),
              line);
        }
      case CardArtwork.mosaic:
        for (var i = 0; i < 3; i++) {
          for (var j = 0; j < 3; j++) {
            final x = 30.0 + 12 * i, y = 1.0 + 13 * j;
            c.drawPath(
                Path()
                  ..moveTo(x, y)
                  ..lineTo(x + 10, y)
                  ..lineTo(x, y + 11)
                  ..close(),
                (i + j).isEven ? fill : line);
          }
        }
      case CardArtwork.sunset:
        c.drawCircle(const Offset(50, 15), 12, fill);
        for (final y in [18.0, 23.0, 28.0, 33.0]) {
          c.drawLine(
              Offset(26, y),
              Offset(60, y),
              Paint()
                ..color = art.base
                ..strokeWidth = 2);
          c.drawLine(Offset(28, y + 1.6), Offset(60, y + 1.6), line);
        }
      case CardArtwork.slate:
        for (final x in [30.0, 39.0, 48.0, 57.0]) {
          c.drawLine(Offset(x, 40), Offset(x + 18, 0), line);
        }
    }
    final chip = RRect.fromRectAndRadius(
        const Rect.fromLTWH(7, 11, 11, 8), const Radius.circular(2));
    c.drawRRect(chip, Paint()..color = const Color(0xfff0dfbc));
    c.drawLine(
        const Offset(7, 15),
        const Offset(12, 15),
        Paint()
          ..color = art.base
          ..strokeWidth = 1);
    c.drawLine(
        const Offset(8, 29),
        const Offset(19, 29),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
    c.restore();
  }

  @override
  bool shouldRepaint(_CardPainter oldDelegate) => art != oldDelegate.art;
}

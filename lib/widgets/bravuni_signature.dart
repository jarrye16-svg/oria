import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Assinatura "by Bravuni" com o símbolo da Bravuni (B branco e raio laranja
/// sobre fundo preto), usada no login, na abertura e em Ajustes.
class BravuniSignature extends StatelessWidget {
  final double fontSize;

  const BravuniSignature({super.key, this.fontSize = 12});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Oria, by Bravuni',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'by',
            style: TextStyle(
              color: OriaTheme.muted,
              fontSize: fontSize,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(width: fontSize * 0.45),
          BravuniMark(size: fontSize * 1.9),
          SizedBox(width: fontSize * 0.4),
          Text(
            'Bravuni',
            style: TextStyle(
              color: OriaTheme.text,
              fontSize: fontSize,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Símbolo da Bravuni em um selo preto arredondado (mesmo visual nos temas
/// claro e escuro).
class BravuniMark extends StatelessWidget {
  final double size;

  const BravuniMark({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          borderRadius: BorderRadius.circular(size * 0.26),
        ),
        child: Padding(
          padding: EdgeInsets.all(size * 0.16),
          child: const CustomPaint(painter: _BravuniMarkPainter()),
        ),
      ),
    );
  }
}

class _BravuniMarkPainter extends CustomPainter {
  const _BravuniMarkPainter();

  // Caixa do desenho original (SVG da marca): x -4..162, y 0..116.
  static const double _minX = -4;
  static const double _minY = 0;
  static const double _w = 166;
  static const double _h = 116;

  static Path _letter() => Path()
    ..moveTo(27, 5)
    ..lineTo(92, 5)
    ..cubicTo(150, 5, 156, 44, 114, 55)
    ..cubicTo(158, 68, 143, 105, 91, 105)
    ..lineTo(9, 105)
    ..lineTo(43, 80)
    ..lineTo(90, 80)
    ..cubicTo(112, 80, 112, 65, 90, 65)
    ..lineTo(63, 65)
    ..lineTo(105, 35)
    ..cubicTo(116, 25, 103, 25, 90, 25)
    ..lineTo(42, 25)
    ..close();

  static Path _bolt() => Path()
    ..moveTo(23, 36)
    ..lineTo(105, 36)
    ..lineTo(0, 112)
    ..lineTo(49, 55)
    ..lineTo(34, 55)
    ..lineTo(5, 72)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width / _w) < (size.height / _h)
        ? size.width / _w
        : size.height / _h;
    final dx = (size.width - _w * scale) / 2 - _minX * scale;
    final dy = (size.height - _h * scale) / 2 - _minY * scale;
    canvas
      ..save()
      ..translate(dx, dy)
      ..scale(scale);
    canvas.drawPath(
      _letter(),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    canvas.drawPath(
      _bolt(),
      Paint()..color = const Color(0xFFFF6900),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BravuniMarkPainter oldDelegate) => false;
}

/// Logo completo da Bravuni (símbolo, nome e "A coragem de criar.") sobre
/// fundo preto, no mesmo visual da arte original.
class BravuniBrandCard extends StatelessWidget {
  final double width;

  const BravuniBrandCard({super.key, this.width = 220});

  @override
  Widget build(BuildContext context) {
    final w = width;
    return Semantics(
      label: 'Bravuni. A coragem de criar.',
      excludeSemantics: true,
      child: Container(
        width: w,
        padding: EdgeInsets.fromLTRB(w * 0.08, w * 0.06, w * 0.08, w * 0.07),
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          borderRadius: BorderRadius.circular(w * 0.08),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: w * 0.42,
              height: w * 0.42 * 116 / 166,
              child: const CustomPaint(painter: _BravuniMarkPainter()),
            ),
            SizedBox(height: w * 0.04),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'BRAVUNI',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: w * 0.135,
                  fontWeight: FontWeight.w700,
                  letterSpacing: w * 0.016,
                  height: 1.1,
                ),
              ),
            ),
            SizedBox(height: w * 0.025),
            Text(
              'A coragem de criar.',
              style: TextStyle(
                color: const Color(0xFFFF7900),
                fontSize: w * 0.048,
                letterSpacing: w * 0.006,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Assinatura discreta "by Bravuni" usada no login, na abertura e em Ajustes.
class BravuniSignature extends StatelessWidget {
  final double fontSize;

  const BravuniSignature({super.key, this.fontSize = 12});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Oria, by Bravuni',
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'by ',
              style: TextStyle(
                color: OriaTheme.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
            TextSpan(
              text: 'Bravuni',
              style: TextStyle(
                color: OriaTheme.text,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: fontSize),
      ),
    );
  }
}

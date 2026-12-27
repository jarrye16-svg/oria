import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Logotipo da Parlavinci (símbolo + nome), na versão que contrasta com o
/// tema atual: letras escuras no tema claro e claras no tema escuro.
class ParlavinciLogo extends StatelessWidget {
  final double height;

  /// Força a versão de letras claras (para fundos escuros).
  final bool onDark;

  const ParlavinciLogo({super.key, this.height = 24, this.onDark = false});

  static const String darkInk = 'assets/images/parlavinci_logo_escura.png';
  static const String lightInk = 'assets/images/parlavinci_logo_clara.png';

  @override
  Widget build(BuildContext context) {
    final useLight = onDark || OriaTheme.isDark;
    return Image.asset(
      useLight ? lightInk : darkInk,
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
  }
}

/// Assinatura "by Parlavinci", usada no login e na abertura.
class ParlavinciSignature extends StatelessWidget {
  final double fontSize;

  const ParlavinciSignature({super.key, this.fontSize = 12});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Ovinci, by Parlavinci',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            'by',
            style: TextStyle(
              color: OriaTheme.muted,
              fontSize: fontSize,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(width: fontSize * 0.5),
          ParlavinciLogo(height: fontSize * 1.9),
        ],
      ),
    );
  }
}

/// Cartão com o logotipo da Parlavinci sobre fundo escuro, usado em Ajustes.
class ParlavinciBrandCard extends StatelessWidget {
  final double width;

  const ParlavinciBrandCard({super.key, this.width = 220});

  @override
  Widget build(BuildContext context) {
    final w = width;
    return Semantics(
      label: 'Um produto Parlavinci',
      excludeSemantics: true,
      child: Container(
        width: w,
        padding: EdgeInsets.fromLTRB(w * 0.1, w * 0.09, w * 0.1, w * 0.08),
        decoration: BoxDecoration(
          color: const Color(0xFF120A14),
          borderRadius: BorderRadius.circular(w * 0.08),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ParlavinciLogo(height: w * 0.2, onDark: true),
            SizedBox(height: w * 0.05),
            Text(
              'Um produto Parlavinci',
              style: TextStyle(
                color: const Color(0xFFA1A1AA),
                fontSize: w * 0.055,
                letterSpacing: w * 0.002,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

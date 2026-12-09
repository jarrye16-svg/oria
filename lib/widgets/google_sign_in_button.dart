import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Botão "Continuar com o Google" no padrão visual do Google
/// (https://developers.google.com/identity/branding-guidelines):
/// fundo branco com borda cinza no tema claro, fundo #131314 no escuro,
/// e o "G" colorido oficial sempre sobre branco.
class GoogleSignInButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String label;

  const GoogleSignInButton({
    super.key,
    required this.onPressed,
    this.label = 'Continuar com o Google',
  });

  static const String logoAsset = 'assets/images/google_g.png';

  @override
  Widget build(BuildContext context) {
    final dark = OriaTheme.isDark;
    final fill = dark ? const Color(0xFF131314) : const Color(0xFFFFFFFF);
    final stroke = dark ? const Color(0xFF8E918F) : const Color(0xFF747775);
    final text = dark ? const Color(0xFFE3E3E3) : const Color(0xFF1F1F1F);
    final enabled = onPressed != null;

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1 : 0.6,
        child: Material(
          color: fill,
          shape: StadiumBorder(side: BorderSide(color: stroke)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFFFFF),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Image.asset(
                        logoAsset,
                        width: 20,
                        height: 20,
                        excludeFromSemantics: true,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: text,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                    // Equilibra o ícone para o texto ficar centralizado.
                    const SizedBox(width: 38),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

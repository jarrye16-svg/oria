import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Aviso de erro fixo dentro do formulário, logo acima do botão de salvar.
///
/// Diferente de um SnackBar, não some sozinho, não fica atrás do teclado nem
/// atrás de uma janela (bottom sheet) e é anunciado pelo leitor de tela.
class FormErrorBanner extends StatelessWidget {
  final String message;

  const FormErrorBanner({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: OriaTheme.errorSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: OriaTheme.errorBorder),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(Icons.error_outline_rounded, color: OriaTheme.danger),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: OriaTheme.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

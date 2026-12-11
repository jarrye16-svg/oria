import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../core/formatters.dart';

/// Aviso de carregamento do mês, usado no lugar de uma tela vazia enquanto
/// os lançamentos chegam (troca de mês ou de casa).
class LoadingMonthBox extends StatelessWidget {
  final DateTime month;

  const LoadingMonthBox({super.key, required this.month});

  @override
  Widget build(BuildContext context) {
    return LoadingBox(label: 'Carregando ${monthLabel(month)}...');
  }
}

/// Caixa "Carregando ..." com indicador circular, no lugar de tela em branco.
class LoadingBox extends StatelessWidget {
  final String label;

  const LoadingBox({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: label,
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
          decoration: BoxDecoration(
            color: OriaTheme.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: OriaTheme.cardBorder),
          ),
          child: Row(
            children: [
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.6),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: OriaTheme.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

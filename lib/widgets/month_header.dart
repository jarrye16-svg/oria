import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../core/formatters.dart';

class MonthHeader extends StatelessWidget {
  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback? onCurrent;

  const MonthHeader({
    super.key,
    required this.month,
    required this.onPrevious,
    required this.onNext,
    this.onCurrent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Row(
        children: [
          _NavButton(
            icon: Icons.chevron_left_rounded,
            label: 'Mês anterior',
            onTap: onPrevious,
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  'Fechamento',
                  style: TextStyle(
                    color: OriaTheme.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  monthLabel(month),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: OriaTheme.text,
                    letterSpacing: -0.4,
                  ),
                ),
                if (onCurrent != null &&
                    monthStart(month) != monthStart(DateTime.now()))
                  TextButton(
                      onPressed: onCurrent, child: const Text('Este mês')),
              ],
            ),
          ),
          _NavButton(
            icon: Icons.chevron_right_rounded,
            label: 'Próximo mês',
            onTap: onNext,
          ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _NavButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Sem rótulo, o VoiceOver anunciava só "botão".
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: OriaTheme.surfaceAlt,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: OriaTheme.blueDark, size: 24),
          ),
        ),
      ),
    );
  }
}

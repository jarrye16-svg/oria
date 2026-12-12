import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../app/theme_controller.dart';

/// Escolha de aparência: Claro, Escuro ou Automático (segue o aparelho).
class ThemeModeSelector extends StatelessWidget {
  const ThemeModeSelector({super.key, this.controller});

  final OriaThemeController? controller;

  static const _options = [
    (ThemeMode.light, 'Claro', Icons.light_mode_rounded),
    (ThemeMode.dark, 'Escuro', Icons.dark_mode_rounded),
    (ThemeMode.system, 'Automático', Icons.brightness_auto_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final themeController = controller ?? OriaThemeController.instance;
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeController,
      builder: (context, mode, _) {
        final systemBrightness = MediaQuery.platformBrightnessOf(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                for (final (value, label, icon) in _options) ...[
                  if (value != ThemeMode.light) const SizedBox(width: 8),
                  Expanded(
                    child: _ThemeOption(
                      label: label,
                      icon: icon,
                      selected: mode == value,
                      onTap: () => themeController.select(value),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Text(
              mode == ThemeMode.system
                  ? 'O Oria acompanha o tema do sistema. Agora está no modo '
                      '${systemBrightness == Brightness.dark ? 'escuro' : 'claro'}.'
                  : 'A troca vale na hora e fica salva neste aparelho.',
              style: TextStyle(
                color: OriaTheme.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = OriaTheme.blue;
    final foreground = selected ? accent : OriaTheme.muted;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: selected
            ? accent.withValues(alpha: OriaTheme.isDark ? 0.16 : 0.10)
            : OriaTheme.surfaceAlt,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: selected ? accent : Colors.transparent,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 24, color: foreground),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                      color: selected ? accent : OriaTheme.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

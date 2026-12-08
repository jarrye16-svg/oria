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
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (value, label, icon) in _options)
                  ChoiceChip(
                    avatar: Icon(icon, size: 18),
                    label: Text(label),
                    selected: mode == value,
                    onSelected: (_) => themeController.select(value),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              mode == ThemeMode.system
                  ? 'Segue o tema do celular ou do computador.'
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

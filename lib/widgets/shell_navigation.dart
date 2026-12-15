import 'package:flutter/material.dart';

import 'oria_icon.dart';

class ShellNavigation extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const ShellNavigation({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });

  static const _destinations = [
    NavigationDestination(icon: OriaIcon(OriaGlyph.home), label: 'Início'),
    NavigationDestination(icon: OriaIcon(OriaGlyph.month), label: 'Mês'),
    NavigationDestination(icon: OriaIcon(OriaGlyph.cards), label: 'Cartões'),
    NavigationDestination(icon: OriaIcon(OriaGlyph.reserve), label: 'Metas'),
    NavigationDestination(icon: OriaIcon(OriaGlyph.analysis), label: 'Análise'),
    NavigationDestination(icon: OriaIcon(OriaGlyph.settings), label: 'Ajustes'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).navigationBarTheme;
    final selectedStyle =
        theme.labelTextStyle?.resolve({WidgetState.selected}) ??
            const TextStyle(fontSize: 12, fontWeight: FontWeight.bold);

    return LayoutBuilder(builder: (context, constraints) {
      final cellWidth = constraints.maxWidth / _destinations.length;
      final fits = _destinations.every((destination) {
        final label = TextPainter(
          text: TextSpan(text: destination.label, style: selectedStyle),
          textScaler: MediaQuery.textScalerOf(context),
          textDirection: Directionality.of(context),
        )..layout();
        final width = label.width;
        label.dispose();
        return width + 8 <= cellWidth;
      });
      if (fits) {
        return NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: onSelected,
          destinations: _destinations,
        );
      }

      return Material(
        color: theme.backgroundColor,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final rowStart in [0, 3])
                Row(children: [
                  for (var index = rowStart; index < rowStart + 3; index++)
                    Expanded(child: _compactDestination(theme, index)),
                ]),
            ],
          ),
        ),
      );
    });
  }

  Widget _compactDestination(NavigationBarThemeData theme, int index) {
    final active = selectedIndex == index;
    final states = {if (active) WidgetState.selected};
    final destination = _destinations[index];
    final onTap = () => onSelected(index);
    return Semantics(
      button: true,
      selected: active,
      label: destination.label,
      onTap: onTap,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: active ? theme.indicatorColor : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                    child: IconTheme.merge(
                      data: theme.iconTheme?.resolve(states) ??
                          const IconThemeData(),
                      child: destination.icon,
                    ),
                  ),
                ),
                Text(destination.label,
                    textAlign: TextAlign.center,
                    style: theme.labelTextStyle?.resolve(states)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

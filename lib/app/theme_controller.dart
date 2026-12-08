import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'platform/browser_theme_color.dart';
import 'theme.dart';

/// Guarda a escolha de tema (Claro, Escuro ou Automático) neste aparelho.
class OriaThemeController extends ValueNotifier<ThemeMode> {
  OriaThemeController() : super(ThemeMode.light);

  static final OriaThemeController instance = OriaThemeController();

  static const storageKey = 'oria.theme_mode';

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      value = decode(prefs.getString(storageKey));
    } catch (_) {
      value = ThemeMode.light;
    }
  }

  Future<void> select(ThemeMode mode) async {
    if (value == mode) return;
    value = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, encode(mode));
    } catch (_) {
      // A troca vale nesta sessão mesmo se o aparelho não salvar.
    }
  }

  /// Brilho efetivo para a escolha atual, dado o tema do aparelho.
  Brightness resolve(Brightness platformBrightness) {
    return switch (value) {
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => platformBrightness,
      ThemeMode.light => Brightness.light,
    };
  }

  static ThemeMode decode(String? raw) {
    return switch (raw) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };
  }

  static String encode(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
  }
}

/// Mantém as cores de [OriaTheme] iguais ao tema ativo do app.
///
/// Quando o tema muda, troca a paleta e reconstrói tudo o que está aberto,
/// sem perder a tela, a rolagem ou os dados carregados.
class OriaThemeSync extends StatefulWidget {
  const OriaThemeSync({super.key, required this.child});

  final Widget child;

  @override
  State<OriaThemeSync> createState() => _OriaThemeSyncState();
}

class _OriaThemeSyncState extends State<OriaThemeSync> {
  Brightness? _applied;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    if (brightness != _applied) {
      final firstBuild = _applied == null;
      _applied = brightness;
      OriaTheme.usePalette(brightness);
      setBrowserThemeColor(OriaTheme.background);
      if (!firstBuild) _rebuildDescendants(context as Element);
    }
    return widget.child;
  }

  static void _rebuildDescendants(Element root) {
    void visit(Element element) {
      element.markNeedsBuild();
      element.visitChildren(visit);
    }

    root.visitChildren(visit);
  }
}

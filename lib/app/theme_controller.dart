import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';

/// Guarda a escolha de tema (Claro, Escuro ou Automático) neste aparelho.
class OriaThemeController extends ValueNotifier<ThemeMode> {
  OriaThemeController({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now,
        super(ThemeMode.light);

  final DateTime Function() _clock;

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

  ThemeMode get effectiveMode => _modeAt(_clock());

  ThemeMode _modeAt(DateTime now) {
    if (value != ThemeMode.system) return value;
    return now.hour >= 19 || now.hour < 7 ? ThemeMode.dark : ThemeMode.light;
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

/// Atualiza o modo automático pelo horário local, inclusive ao retomar o app.
class OriaThemeSchedule extends StatefulWidget {
  const OriaThemeSchedule({
    super.key,
    required this.controller,
    required this.builder,
  });

  final OriaThemeController controller;
  final Widget Function(BuildContext context, ThemeMode mode) builder;

  @override
  State<OriaThemeSchedule> createState() => _OriaThemeScheduleState();
}

class _OriaThemeScheduleState extends State<OriaThemeSchedule>
    with WidgetsBindingObserver {
  late ThemeMode _mode;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _mode = widget.controller.effectiveMode;
    widget.controller.addListener(_refresh);
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void didUpdateWidget(OriaThemeSchedule oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller == oldWidget.controller) return;
    oldWidget.controller.removeListener(_refresh);
    widget.controller.addListener(_refresh);
    _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() {
    _timer?.cancel();
    final controller = widget.controller;
    final now = controller._clock();
    final mode = controller._modeAt(now);
    if (mode != _mode) setState(() => _mode = mode);
    if (controller.value == ThemeMode.system) {
      final elapsed = Duration(
        seconds: now.second,
        milliseconds: now.millisecond,
        microseconds: now.microsecond,
      );
      _timer = Timer(const Duration(minutes: 1) - elapsed, _refresh);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _mode);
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

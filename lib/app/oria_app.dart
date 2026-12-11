import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../screens/auth_gate.dart';
import 'theme.dart';
import 'theme_controller.dart';

class OriaApp extends StatelessWidget {
  const OriaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: OriaThemeController.instance,
      builder: (context, mode, _) {
        return MaterialApp(
          title: 'Oria',
          debugShowCheckedModeBanner: false,
          theme: OriaTheme.light(),
          darkTheme: OriaTheme.dark(),
          themeMode: mode,
          themeAnimationDuration: Duration.zero,
          // Calendário, relógio e botões padrão (Cancelar/OK, Selecionar
          // data...) em português, como o resto do app.
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) =>
              OriaThemeSync(child: child ?? const SizedBox.shrink()),
          home: const AuthGate(),
        );
      },
    );
  }
}

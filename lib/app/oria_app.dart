import 'package:flutter/material.dart';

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
          builder: (context, child) =>
              OriaThemeSync(child: child ?? const SizedBox.shrink()),
          home: const AuthGate(),
        );
      },
    );
  }
}

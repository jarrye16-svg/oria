import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../screens/auth_gate.dart';
import 'theme.dart';
import 'theme_controller.dart';

class OriaApp extends StatelessWidget {
  const OriaApp({super.key, this.home = const AuthGate(), this.previewLabel});

  final Widget home;
  final String? previewLabel;

  @override
  Widget build(BuildContext context) {
    return OriaThemeSchedule(
      controller: OriaThemeController.instance,
      builder: (context, mode) {
        return MaterialApp(
          title: previewLabel == null ? 'Ovinci' : 'Ovinci Preview',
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
          builder: (context, child) {
            final content = child ?? const SizedBox.shrink();
            final label = previewLabel;
            return OriaThemeSync(
              child: label == null
                  ? content
                  : Column(
                      children: [
                        Material(
                          color: const Color(0xFF312E81),
                          child: SafeArea(
                            bottom: false,
                            child: SizedBox(
                              width: double.infinity,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                child: Text(label,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 11)),
                              ),
                            ),
                          ),
                        ),
                        Expanded(child: content),
                      ],
                    ),
            );
          },
          home: home,
        );
      },
    );
  }
}

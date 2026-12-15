import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/oria_app.dart';
import 'app/theme.dart';
import 'app/theme_controller.dart';
import 'core/browser_chrome.dart';
import 'core/supabase_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await initializeDateFormatting('pt_BR');

  final themeController = OriaThemeController.instance;
  await themeController.load();
  OriaTheme.usePalette(themeController.effectiveMode == ThemeMode.dark
      ? Brightness.dark
      : Brightness.light);

  const config = SupabaseRuntimeConfig.fromEnvironment();

  if (config.isMissing) {
    runApp(const MissingConfigApp());
    return;
  }

  await Supabase.initialize(
    url: config.url,
    publishableKey: config.publishableKey,
  );

  runApp(const OriaApp());
  WidgetsBinding.instance.addPostFrameCallback((_) => hideStartupLoading());
}

class MissingConfigApp extends StatelessWidget {
  const MissingConfigApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFFEFF6FF),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              margin: const EdgeInsets.all(24),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'Configuração pendente',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Informe SUPABASE_URL e SUPABASE_ANON_KEY usando --dart-define para iniciar o Ovinci.',
                    ),
                    SizedBox(height: 12),
                    SelectableText(
                      'flutter run -d chrome --dart-define=SUPABASE_URL=https://seu-projeto.supabase.co --dart-define=SUPABASE_ANON_KEY=sua_anon_key',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

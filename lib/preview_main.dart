import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/oria_app.dart';
import 'app/theme.dart';
import 'app/theme_controller.dart';
import 'core/browser_chrome.dart';
import 'core/preview_config.dart';
import 'preview/demo_data.dart';
import 'screens/auth_gate.dart';
import 'screens/shell_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const config = PreviewConfig.fromEnvironment();
  if (!isOriaPreview || !config.isAllowed) {
    runApp(const MaterialApp(
      home: Scaffold(
        body: Center(
            child:
                Text('OVINCI PREVIEW · Ambiente de homologação indisponível.')),
      ),
    ));
    WidgetsBinding.instance.addPostFrameCallback((_) => hideStartupLoading());
    return;
  }

  SharedPreferences.setPrefix('oria-preview.');
  await initializeDateFormatting('pt_BR');
  final theme = OriaThemeController.instance;
  await theme.load();
  OriaTheme.usePalette(theme.effectiveMode == ThemeMode.dark
      ? Brightness.dark
      : Brightness.light);

  await Supabase.initialize(
    url: config.mock ? previewMockUrl : config.url,
    publishableKey: config.mock ? 'local-preview-key' : config.key,
    httpClient: config.mock ? demoClient : null,
    authOptions: FlutterAuthClientOptions(
      detectSessionInUri: !config.mock,
      autoRefreshToken: !config.mock,
      persistSession: !config.mock,
      localStorage: config.mock
          ? null
          : SharedPreferencesLocalStorage(
              persistSessionKey: 'oria-preview.${config.projectRef}.session',
            ),
    ),
  );

  if (config.mock) {
    await Supabase.instance.client.auth.signInWithPassword(
      email: email,
      password: 'preview-fixture',
    );
  }
  const commit =
      String.fromEnvironment('ORIA_PREVIEW_COMMIT', defaultValue: 'local');
  final shortCommit = commit.length > 8 ? commit.substring(0, 8) : commit;
  final suffix = config.mock ? ' · Dados fictícios' : '';
  runApp(OriaApp(
    home: config.mock ? const ShellScreen(house: demoHouse) : const AuthGate(),
    previewLabel:
        'OVINCI PREVIEW · Ambiente de homologação\n$previewVersion · $shortCommit$suffix',
  ));
  WidgetsBinding.instance.addPostFrameCallback((_) => hideStartupLoading());
}

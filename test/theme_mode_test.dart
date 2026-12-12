import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oria/app/theme.dart';
import 'package:oria/app/theme_controller.dart';
import 'package:oria/widgets/theme_mode_selector.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    OriaTheme.usePalette(Brightness.light);
  });

  tearDown(() => OriaTheme.usePalette(Brightness.light));

  test('começa no claro e guarda a escolha no aparelho', () async {
    final controller = OriaThemeController();
    await controller.load();
    expect(controller.value, ThemeMode.light);

    await controller.select(ThemeMode.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(OriaThemeController.storageKey), 'dark');

    final reopened = OriaThemeController();
    await reopened.load();
    expect(reopened.value, ThemeMode.dark);
  });

  test('automático segue o tema do aparelho', () {
    final controller = OriaThemeController()..value = ThemeMode.system;
    expect(controller.resolve(Brightness.dark), Brightness.dark);
    expect(controller.resolve(Brightness.light), Brightness.light);
    expect(OriaThemeController.decode('qualquer'), ThemeMode.light);
  });

  test('o tema claro mantém as cores de hoje', () {
    expect(OriaTheme.background, const Color(0xFFF4F7FC));
    expect(OriaTheme.surface, const Color(0xFFFFFFFF));
    expect(OriaTheme.blue, const Color(0xFF2453D4));
    expect(OriaTheme.light().brightness, Brightness.light);
    expect(OriaTheme.light().scaffoldBackgroundColor, const Color(0xFFF4F7FC));
  });

  test('o tema escuro troca fundo, superfície e texto', () {
    OriaTheme.usePalette(Brightness.dark);
    expect(OriaTheme.isDark, isTrue);
    expect(OriaTheme.background, OriaPalette.dark.background);
    expect(OriaTheme.text, OriaPalette.dark.text);
    expect(OriaTheme.dark().brightness, Brightness.dark);
    expect(
        OriaTheme.dark().scaffoldBackgroundColor, OriaPalette.dark.background);
  });

  testWidgets('trocar em Aparência muda o tema na hora', (tester) async {
    final controller = OriaThemeController();
    await tester.pumpWidget(
      ValueListenableBuilder<ThemeMode>(
        valueListenable: controller,
        builder: (context, mode, _) => MaterialApp(
          theme: OriaTheme.light(),
          darkTheme: OriaTheme.dark(),
          themeMode: mode,
          themeAnimationDuration: Duration.zero,
          builder: (context, child) => OriaThemeSync(child: child!),
          home: Scaffold(
            body: Builder(
              builder: (context) => ColoredBox(
                key: const Key('fundo'),
                color: OriaTheme.surface,
                child: ThemeModeSelector(controller: controller),
              ),
            ),
          ),
        ),
      ),
    );

    Color fundo() =>
        tester.widget<ColoredBox>(find.byKey(const Key('fundo'))).color;

    expect(fundo(), OriaPalette.light.surface);

    await tester.tap(find.text('Escuro'));
    await tester.pumpAndSettle();
    expect(controller.value, ThemeMode.dark);
    expect(OriaTheme.isDark, isTrue);
    expect(fundo(), OriaPalette.dark.surface);

    await tester.tap(find.text('Claro'));
    await tester.pumpAndSettle();
    expect(OriaTheme.isDark, isFalse);
    expect(fundo(), OriaPalette.light.surface);
  });

  testWidgets('Automático acompanha mudanças no tema do aparelho',
      (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    final controller = OriaThemeController()..value = ThemeMode.system;

    await tester.pumpWidget(
      ValueListenableBuilder<ThemeMode>(
        valueListenable: controller,
        builder: (context, mode, _) => MaterialApp(
          theme: OriaTheme.light(),
          darkTheme: OriaTheme.dark(),
          themeMode: mode,
          themeAnimationDuration: Duration.zero,
          builder: (context, child) => OriaThemeSync(child: child!),
          home: Scaffold(
            body: Column(
              children: [
                ThemeModeSelector(controller: controller),
                Expanded(
                  child: Builder(
                    builder: (context) => ColoredBox(
                      key: const Key('fundo-automatico'),
                      color: OriaTheme.surface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    Color fundo() => tester
        .widget<ColoredBox>(find.byKey(const Key('fundo-automatico')))
        .color;

    expect(fundo(), OriaPalette.light.surface);
    expect(find.textContaining('Agora está no modo claro.'), findsOneWidget);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(OriaTheme.isDark, isTrue);
    expect(fundo(), OriaPalette.dark.surface);
    expect(find.textContaining('Agora está no modo escuro.'), findsOneWidget);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(OriaTheme.isDark, isFalse);
    expect(fundo(), OriaPalette.light.surface);

    tester.platformDispatcher.clearPlatformBrightnessTestValue();
  });
}

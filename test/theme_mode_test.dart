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

  test('automático usa o horário local, inclusive na virada do dia', () async {
    SharedPreferences.setMockInitialValues(
        {OriaThemeController.storageKey: 'system'});
    var now = DateTime(2026, 12, 14, 6, 59, 59);
    final controller = OriaThemeController(clock: () => now);
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.value, ThemeMode.system);
    expect(controller.effectiveMode, ThemeMode.dark);

    now = DateTime(2026, 12, 14, 7);
    expect(controller.effectiveMode, ThemeMode.light);
    now = DateTime(2026, 12, 14, 18, 59, 59);
    expect(controller.effectiveMode, ThemeMode.light);
    now = DateTime(2026, 12, 14, 19);
    expect(controller.effectiveMode, ThemeMode.dark);
    now = DateTime(2026, 12, 15);
    expect(controller.effectiveMode, ThemeMode.dark);

    await controller.select(ThemeMode.light);
    expect(controller.effectiveMode, ThemeMode.light);
    now = DateTime(2026, 12, 15, 12);
    await controller.select(ThemeMode.dark);
    expect(controller.effectiveMode, ThemeMode.dark);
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
      OriaThemeSchedule(
        controller: controller,
        builder: (context, mode) => MaterialApp(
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

  testWidgets('Automático muda às 19h aberto e às 7h ao retomar',
      (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    var now = DateTime(2026, 12, 14, 18, 59, 59);
    final controller = OriaThemeController(clock: () => now)
      ..value = ThemeMode.system;
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      OriaThemeSchedule(
        controller: controller,
        builder: (context, mode) => MaterialApp(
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

    now = DateTime(2026, 12, 14, 19);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(OriaTheme.isDark, isTrue);
    expect(fundo(), OriaPalette.dark.surface);
    expect(find.textContaining('Agora está no modo escuro.'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    now = DateTime(2026, 12, 15, 7);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(OriaTheme.isDark, isFalse);
    expect(fundo(), OriaPalette.light.surface);
    expect(find.textContaining('Agora está no modo claro.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}

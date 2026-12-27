import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oria/app/theme.dart';
import 'package:oria/core/formatters.dart';
import 'package:oria/models/house.dart';
import 'package:oria/screens/goals_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const house = House(id: 'house-test', name: 'Casa de testes', role: 'admin');
  final goals = <String, Map<String, dynamic>>{};
  final movements = <Map<String, dynamic>>[];
  var writes = 0;

  void seed(String id, String name, double amount, {String? deadline}) {
    goals[id] = {
      'id': id,
      'house_id': house.id,
      'name': name,
      'owner_name': 'Casa',
      'target_amount': 100.0,
      'current_amount': amount,
      'target_date': deadline,
      'is_active': true,
    };
  }

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('pt_BR');
    await Supabase.initialize(
      url: 'https://goals-test.invalid',
      publishableKey: 'fixture',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        persistSession: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((request) async {
        Object rows = [];
        final query = request.url.queryParameters;
        final id = query['id']?.replaceFirst('eq.', '');
        Map<String, dynamic> payload() =>
            jsonDecode(request.body) as Map<String, dynamic>;
        if (request.url.path.endsWith('/goals')) {
          switch (request.method) {
            case 'GET':
              expectSync(query['house_id'], 'eq.${house.id}');
              rows = goals.values.toList();
            case 'POST':
              final data = payload();
              expectSync(data['house_id'], house.id);
              goals[data['id'] as String] = data;
              writes++;
            case 'PATCH':
              final data = payload();
              expectSync(data['house_id'], house.id);
              goals[id!]!.addAll(data);
              writes++;
              rows = [
                {'id': id}
              ];
            case 'DELETE':
              goals.remove(id);
              writes++;
              rows = [
                {'id': id}
              ];
          }
        } else if (request.url.path.endsWith('/goal_movements')) {
          if (request.method == 'POST') {
            final data = payload();
            expectSync(data['house_id'], house.id);
            final target = goals[data['goal_id']]!;
            final amount = data['amount'] as num;
            target['current_amount'] = (target['current_amount'] as num) +
                (data['kind'] == 'withdraw' ? -amount : amount);
            movements.add({...data, 'created_at': '2026-12-13T12:00:00Z'});
            writes++;
          } else {
            rows = movements
                .where((row) => 'eq.${row['goal_id']}' == query['goal_id'])
                .toList();
          }
        }
        return http.Response(jsonEncode(rows), 200,
            request: request, headers: {'content-type': 'application/json'});
      }),
    );
  });

  setUp(() {
    goals.clear();
    movements.clear();
    writes = 0;
  });

  Future<void> tap(WidgetTester tester, Finder target) async {
    if (target.evaluate().isEmpty) {
      await tester.scrollUntilVisible(target, 160,
          scrollable: find.byType(Scrollable).first);
    }
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Finder card(String id, Finder child) =>
      find.descendant(of: find.byKey(ValueKey(id)), matching: child);

  Widget screen(GlobalKey<GoalsScreenState> key,
      {bool reduceMotion = false, Brightness brightness = Brightness.light}) {
    return MaterialApp(
      theme:
          brightness == Brightness.dark ? OriaTheme.dark() : OriaTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: Scaffold(
          body: GoalsScreen(key: key, house: house, onRefresh: () async {})),
    );
  }

  testWidgets('estado vazio, cadastro, edição e exclusão confirmada',
      (tester) async {
    final key = GlobalKey<GoalsScreenState>();
    await tester.pumpWidget(screen(key));
    await tester.pumpAndSettle();
    expect(find.text('Porquinhos'), findsOneWidget);
    expect(find.text('PORQUINHO'), findsNothing);
    expect(find.text('Nenhum porquinho criado'), findsOneWidget);
    expect(find.text('0 de 0 conquistadas'), findsOneWidget);
    key.currentState!.createGoal();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Viagem');
    await tester.enterText(find.byType(TextField).at(1), '100,00');
    await tap(tester, find.text('Salvar meta'));
    final id = goals.keys.single;
    expect(writes, 1);
    expect(goals[id]!['name'], 'Viagem');
    expect(find.text('Viagem'), findsOneWidget);
    expect(find.text('1 em andamento'), findsOneWidget);
    expect(card(id, find.text('0%')), findsOneWidget);
    expect(card(id, find.text('Faltam ${money(100)}')), findsOneWidget);

    goals[id]!['target_date'] = '2027-02-01';
    await tester.pumpWidget(screen(GlobalKey<GoalsScreenState>()));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Opções de Viagem'));
    await tap(tester, find.text('Editar'));
    await tester.enterText(find.byType(TextField).first, 'Viagem em família');
    await tap(tester, find.text('Salvar meta'));
    expect(goals[id]!['target_date'], '2027-02-01');
    expect(find.text('Viagem em família'), findsOneWidget);

    await tap(tester, find.byTooltip('Opções de Viagem em família'));
    await tap(tester, find.text('Apagar'));
    expect(find.text('Apagar porquinho?'), findsOneWidget);
    await tap(tester, find.text('Cancelar'));
    expect(goals, hasLength(1));
    expect(writes, 2);
    await tap(tester, find.byTooltip('Opções de Viagem em família'));
    await tap(tester, find.text('Apagar'));
    await tap(tester, find.widgetWithText(FilledButton, 'Apagar'));
    expect(writes, 3);
    expect(goals, isEmpty);
    expect(find.text('Nenhum porquinho criado'), findsOneWidget);
  });

  testWidgets('saldos reais da tela, conquista, histórico e retirada',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    seed('zero', 'Casa nova', 0);
    seed('partial', 'Reserva', 60);
    seed('won', 'Carro', 100);
    seed('above', 'Viagem', 125);
    await tester.pumpWidget(screen(GlobalKey<GoalsScreenState>()));
    await tester.pumpAndSettle();
    expect(find.text('Total reservado'), findsOneWidget);
    expect(find.text(money(285)), findsOneWidget);
    expect(find.text('2 em andamento'), findsOneWidget);
    expect(find.text('2 de 4 conquistadas'), findsOneWidget);
    expect(find.byKey(const ValueKey('goal-celebration')), findsNothing);
    for (final (id, pct) in [
      ('zero', '0%'),
      ('partial', '60%'),
      ('won', '100%'),
      ('above', '125%')
    ]) {
      final target = card(id, find.text(pct));
      if (target.evaluate().isEmpty) {
        await tester.scrollUntilVisible(target, 140);
      }
      expect(target, findsOneWidget);
      final progress = tester.widget<LinearProgressIndicator>(
          card(id, find.byType(LinearProgressIndicator)));
      expect(
          progress.value,
          id == 'zero'
              ? 0
              : id == 'partial'
                  ? .6
                  : 1);
      expect(progress.color,
          id == 'won' || id == 'above' ? OriaTheme.success : OriaTheme.blue);
    }
    expect(find.text('Faltam ${money(0)}'), findsNothing);

    Future<void> move(String amount, {bool withdraw = false}) async {
      final button = card('partial', find.text('Movimentar'));
      await tester.scrollUntilVisible(button, -130);
      await tap(tester, button);
      if (withdraw) await tap(tester, find.text('Retirada'));
      await tester.enterText(find.byType(TextField).first, amount);
      await tap(tester, find.text('Salvar movimentação'));
    }

    await move('40,00');
    expect(goals['partial']!['current_amount'], 100);
    final badge = find.byKey(const ValueKey('goal-celebration'));
    expect(badge, findsOneWidget);
    expect(tester.widget<ScaleTransition>(badge).scale.value, 1);
    expect(card('partial', find.text('Meta conquistada!')), findsOneWidget);
    await tap(tester, card('partial', find.text('Histórico')));
    expect(find.text('Aporte • ${money(40)}'), findsOneWidget);
    await tap(tester, find.text('Fechar'));

    await tester.pumpWidget(screen(GlobalKey<GoalsScreenState>()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('goal-celebration')), findsNothing);
    expect(find.text('3 de 4 conquistadas'), findsOneWidget);
    expect(find.text(money(325)), findsOneWidget);

    await move('15,00', withdraw: true);
    expect(goals['partial']!['current_amount'], 85);
    expect(card('partial', find.text('85%')), findsOneWidget);
    expect(card('partial', find.text('Meta conquistada!')), findsNothing);
    expect(card('partial', find.text('Faltam ${money(15)}')), findsOneWidget);
    await tap(tester, card('partial', find.text('Histórico')));
    expect(find.text('Retirada • ${money(15)}'), findsOneWidget);
    await tap(tester, find.text('Fechar'));
    await tester.scrollUntilVisible(find.text('Total reservado'), -140);
    expect(find.text('2 de 4 conquistadas'), findsOneWidget);
    expect(find.text(money(310)), findsOneWidget);
  });

  testWidgets(
      'tela estreita ampliada em tema escuro respeita reduzir movimento',
      (tester) async {
    seed('reduce', 'Reserva de emergência', 90);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 900);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    OriaTheme.usePalette(Brightness.dark);
    addTearDown(() => OriaTheme.usePalette(Brightness.light));
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(screen(GlobalKey<GoalsScreenState>(),
        reduceMotion: true, brightness: Brightness.dark));
    await tester.pumpAndSettle();
    final bar = find.byWidgetPredicate((widget) =>
        widget is LinearProgressIndicator &&
        widget.semanticsLabel == 'Progresso de Reserva de emergência');
    await tester.scrollUntilVisible(bar, 130);
    await tester.ensureVisible(bar);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(bar).label,
        contains('Progresso de Reserva de emergência'));
    expect(find.byTooltip('Opções de Reserva de emergência'), findsOneWidget);
    await tap(tester, find.text('Movimentar'));
    await tester.enterText(find.byType(TextField).first, '10,00');
    await tap(tester, find.text('Salvar movimentação'));
    expect(find.text('Meta conquistada!'), findsOneWidget);
    expect(find.byKey(const ValueKey('goal-celebration')), findsNothing);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(1440, 900);
    tester.platformDispatcher.textScaleFactorTestValue = 1;
    await tester.pumpAndSettle();
    final progress = tester.getRect(bar);
    expect(progress.width, lessThan(720));
    expect(progress.center.dx, closeTo(720, 5));
    expect(tester.takeException(), isNull);
  });
}

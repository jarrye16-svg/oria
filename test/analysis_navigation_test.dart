import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oria/app/theme.dart';
import 'package:oria/core/formatters.dart';
import 'package:oria/models/house.dart';
import 'package:oria/screens/reports_screen.dart';
import 'package:oria/screens/shell_screen.dart';
import 'package:oria/screens/entry_form_screen.dart';
import 'package:oria/screens/vinci_screen.dart';
import 'package:oria/widgets/shell_navigation.dart';
import 'package:oria/widgets/summary_card.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const house = House(id: 'test-house', name: 'Casa de teste', role: 'admin');
  final current = monthStart(DateTime.now());
  final older = DateTime(current.year, current.month - 1);
  final empty = DateTime(current.year, current.month - 2);
  final requests = <http.Request>[];
  var includeOverdue = false;
  var includeCard = false;
  final createdCards = <Map<String, dynamic>>[];
  final groups = <Map<String, dynamic>>[];

  Map<String, dynamic> entry(
          String id, DateTime month, int amount, String type, String status) =>
      {
        'id': id,
        'house_id': house.id,
        'title': 'Lançamento de teste $id',
        'amount': amount,
        'type': type,
        'status': status,
        'competence_month': isoDate(month),
      };

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('pt_BR');
    await Supabase.initialize(
      url: 'https://oria-test.invalid',
      publishableKey: 'test',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        persistSession: false,
      ),
      httpClient: MockClient((request) async {
        requests.add(request);
        var rows = <Map<String, dynamic>>[];
        final query = request.url.queryParametersAll;
        if (request.url.path.endsWith('/financial_cards')) {
          if (request.method == 'POST') {
            final data = jsonDecode(request.body) as Map<String, dynamic>;
            expect(data['house_id'], house.id);
            createdCards.add(data);
            return http.Response('', 201, request: request);
          }
          rows = [
            if (includeCard)
              {
                'id': 'card-test',
                'house_id': house.id,
                'name': 'Cartão de teste',
                'owner_name': 'Casa de teste',
                'closing_day': 5,
                'due_day': 15
              },
            ...createdCards,
          ];
        }
        if (request.url.path.endsWith('/entry_groups')) {
          if (request.method == 'POST') {
            final data = jsonDecode(request.body) as Map<String, dynamic>;
            expect(data['house_id'], house.id);
            final created = {...data, 'id': 'tag-${groups.length}'};
            groups.add(created);
            return http.Response(jsonEncode(created), 201,
                request: request,
                headers: {'content-type': 'application/json'});
          }
          rows = groups;
        }
        if (request.method == 'POST' && request.url.path.endsWith('/entries')) {
          final data = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
              jsonEncode([
                {'id': data['id'], 'updated_at': '2026-12-13T12:00:00Z'}
              ]),
              201,
              request: request,
              headers: {'content-type': 'application/json'});
        }
        if (request.method == 'GET' &&
            request.url.path.endsWith('/entries') &&
            !query.containsKey('goal_id') &&
            !query.containsKey('mode') &&
            (query['offset']?.firstOrNull ?? '0') == '0') {
          expect(query['house_id'], ['eq.test-house']);
          rows = [
            entry('ci', current, 1730, 'income', 'paid'),
            {
              ...entry('cp', current, 331, 'expense', 'paid'),
              'due_date':
                  isoDate(DateTime.now().subtract(const Duration(days: 2)))
            },
            entry('cu', current, 214, 'expense', 'pending'),
            entry('oi', older, 821, 'income', 'paid'),
            entry('op', older, 152, 'expense', 'paid'),
            {
              ...entry('ou', older, 34, 'expense', 'pending'),
              'due_date': isoDate(DateTime.now().add(const Duration(days: 1)))
            },
            if (includeOverdue)
              {
                ...entry('overdue', current, 70, 'expense', 'pending'),
                'due_date':
                    isoDate(DateTime.now().subtract(const Duration(days: 1)))
              },
          ]
              .where((row) => (query['competence_month'] ?? []).every((filter) {
                    final date = row['competence_month'] as String;
                    final pivot = filter.substring(filter.indexOf('.') + 1);
                    if (filter.startsWith('eq.')) return date == pivot;
                    if (filter.startsWith('gte.'))
                      return date.compareTo(pivot) >= 0;
                    if (filter.startsWith('lt.'))
                      return date.compareTo(pivot) < 0;
                    return true;
                  }))
              .toList();
        }
        return http.Response(jsonEncode(rows), 200,
            request: request, headers: {'content-type': 'application/json'});
      }),
    );
  });

  Future<void> openVinci(WidgetTester tester) async {
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Falar com o Vinci'));
    await tester.pumpAndSettle();
  }

  testWidgets('Análise reaproveita o relatório e mantém o mês em todas as abas',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: OriaTheme.light(),
      home: const ShellScreen(house: house, vinciEnabled: true),
    ));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Vinci'), findsOneWidget);
    expect(find.text('Vinci'), findsOneWidget);
    expect(find.text('Assistente da casa'), findsNothing);
    expect(find.text('Precisa de atenção'), findsNothing);
    expect(find.text('Vigia da casa'), findsNothing);
    expect(find.text('Ver análise do mês'), findsNothing);
    expect(find.byType(ReportsScreen), findsNothing);
    expect(find.byKey(const ValueKey('vinci-overdue')), findsNothing);
    await openVinci(tester);
    await tester.tap(find.text('Atenção e Vigia'));
    await tester.pumpAndSettle();
    expect(find.text('Precisa de atenção'), findsOneWidget);
    expect(find.text('Definir data'), findsWidgets);
    await tester.tap(find.text('Atenção e Vigia'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'simular 600 em 3 parcelas');
    await tester.tap(find.byTooltip('Enviar mensagem'));
    await tester.pumpAndSettle();
    expect(find.textContaining(money(985)), findsOneWidget);
    expect(find.text('Revisar lançamento'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    final nav = find.byType(ShellNavigation);
    final labels = ['Início', 'Mês', 'Cartões', 'Metas', 'Análise', 'Ajustes'];
    final positions = labels
        .map((label) => tester.getTopLeft(
              find.descendant(of: nav, matching: find.text(label)),
            ))
        .toList();
    for (var i = 1; i < positions.length; i++) {
      expect(
          positions[i].dy > positions[i - 1].dy ||
              positions[i].dx > positions[i - 1].dx,
          isTrue);
    }
    final homeNav = find.descendant(
        of: find.byType(ShellNavigation), matching: find.text('Análise'));
    Future<Map<String, String>> homeTotals() async {
      final entrance = find.descendant(
          of: find.byType(SummaryCard), matching: find.text('Entradas'));
      await tester.scrollUntilVisible(entrance, 220,
          scrollable: find.byType(Scrollable).first);
      return {
        for (final card
            in tester.widgetList<SummaryCard>(find.byType(SummaryCard)))
          card.title: card.value,
      };
    }

    final currentTotals = await homeTotals();
    expect(currentTotals, {
      'Entradas': money(1730),
      'Saídas': money(545),
      'Pago no mês': money(331),
      'Saldo previsto': money(1185),
    });
    await tester.tap(homeNav);
    await tester.pumpAndSettle();

    final report = find.byType(ReportsScreen);
    expect(report, findsOneWidget);
    expect(tester.widget<ReportsScreen>(report).month, current);
    expect(find.text(currentTotals['Saldo previsto']!), findsWidgets);
    final analysisScroll =
        find.descendant(of: report, matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('Fechamento do mês'), 180,
        scrollable: analysisScroll);
    for (final key in ['Entradas', 'Saídas', 'Pago no mês']) {
      final value = find.text(currentTotals[key]!);
      await tester.scrollUntilVisible(value, 135, scrollable: analysisScroll);
      expect(value, findsWidgets);
    }
    await tester.scrollUntilVisible(find.byTooltip('Mês anterior'), -260,
        scrollable: analysisScroll);
    await tester.ensureVisible(find.byTooltip('Mês anterior'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mês anterior'));
    await tester.pumpAndSettle();
    expect(tester.widget<ReportsScreen>(report).month, older);
    expect(find.text(money(635)), findsWidgets);

    final reportScroll =
        find.descendant(of: report, matching: find.byType(Scrollable)).first;
    expect(find.byType(FloatingActionButton), findsNothing);
    await tester.scrollUntilVisible(find.text('Fechamento do mês'), 180,
        scrollable: reportScroll);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text(money(821)), findsWidgets);
    expect(find.text(money(186)), findsWidgets);
    expect(find.text(money(152)), findsWidgets);
    final oldReportTotals = [money(821), money(186), money(152), money(635)];

    await tester.tap(find.descendant(of: nav, matching: find.text('Início')));
    await tester.pumpAndSettle();
    final olderTotals = await homeTotals();
    expect([
      olderTotals['Entradas'],
      olderTotals['Saídas'],
      olderTotals['Pago no mês'],
      olderTotals['Saldo previsto'],
    ], oldReportTotals);

    await tester.tap(find.descendant(of: nav, matching: find.text('Mês')));
    await tester.pumpAndSettle();
    expect(find.text(monthLabel(older)), findsOneWidget);
    expect(find.text('Ver análise do mês'), findsNothing);
    await tester.tap(homeNav);
    await tester.pumpAndSettle();
    expect(report, findsOneWidget);
    expect(tester.widget<ReportsScreen>(report).month, older);

    await tester.tap(find.descendant(of: nav, matching: find.text('Ajustes')));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Organização financeira'), findsNothing);
    expect(find.text('Controle mensal'), findsNothing);
    await tester.tap(homeNav);
    await tester.pumpAndSettle();
    expect(report, findsOneWidget);
    expect(tester.widget<ReportsScreen>(report).month, older);
    expect(find.byType(ReportsScreen, skipOffstage: false), findsOneWidget);
    expect(
        requests.where((request) =>
            ['POST', 'PATCH', 'DELETE'].contains(request.method) &&
            request.url.path.endsWith('/entries')),
        isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Vinci edita em uma folha e salva uma única vez após confirmar',
      (tester) async {
    requests.clear();
    await tester.pumpWidget(MaterialApp(
        theme: OriaTheme.light(),
        home: const ShellScreen(house: house, vinciEnabled: true)));
    await tester.pumpAndSettle();
    await openVinci(tester);
    await tester.enterText(find.byType(TextField), 'jantar 120 dividido');
    await tester.tap(find.byTooltip('Enviar mensagem'));
    await tester.pumpAndSettle();
    final groupPosts = () => requests.where((request) =>
        request.method == 'POST' && request.url.path.endsWith('/entry_groups'));
    expect(groupPosts(), isEmpty);
    expect(find.text('Não encontrei a tag Restaurantes. Quer que eu crie?'),
        findsOneWidget);
    Future<void> choose(String label) async {
      final chip = find.widgetWithText(ActionChip, label);
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }

    await choose('Não');
    expect(groupPosts(), isEmpty);
    expect(find.byType(VinciScreen), findsOneWidget);
    final posts = () => requests.where((request) =>
        request.method == 'POST' && request.url.path.endsWith('/entries'));
    expect(posts(), isEmpty);
    await tester.enterText(find.byType(TextField), 'não, foi 180');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(posts(), isEmpty);
    final save = find.widgetWithText(FilledButton, 'Salvar');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(posts(), hasLength(1));
    final payload = jsonDecode(posts().single.body) as Map<String, dynamic>;
    expect(payload['amount'], 180);
    expect(payload['notes'], contains('metade'));
    expect(find.text('Lançamento salvo.'), findsWidgets);
    expect(find.text('Desfazer'), findsWidgets);
    expect(find.widgetWithText(FilledButton, 'Salvar'), findsNothing);
    expect(groupPosts(), isEmpty);
    await tester.enterText(
        find.byType(TextField), 'carro 300 hoje dividido todo mês');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.text('Não encontrei a tag Carro. Quer que eu crie?'),
        findsOneWidget);
    await choose('Sim');
    expect(groupPosts(), hasLength(1));
    expect(find.text('Quando vence?'), findsNothing);
    expect(find.text('Quer repetir todo mês?'), findsNothing);
    expect(find.text('Quer dividir com alguém da casa?'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Salvar'), findsOneWidget);
    expect(posts(), hasLength(1));
    await tester.enterText(
        find.byType(TextField), 'carro 320 hoje dividido todo mês');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ActionChip, 'Sim'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Salvar'), findsOneWidget);
    expect(groupPosts(), hasLength(1));
  });

  testWidgets('Vinci abre o formulário manual e só sinaliza atraso pendente',
      (tester) async {
    includeOverdue = true;
    addTearDown(() => includeOverdue = false);
    await tester.pumpWidget(MaterialApp(
        theme: OriaTheme.light(),
        home: const ShellScreen(house: house, vinciEnabled: true)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('vinci-overdue')), findsOneWidget);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.text('Lançamento de teste overdue'), findsOneWidget);
    expect(find.text('Pagar'), findsOneWidget);
    await tester.tap(find.text('Novo lançamento'));
    await tester.pumpAndSettle();
    expect(find.byType(EntryFormScreen), findsOneWidget);
    expect(find.byType(VinciScreen), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await openVinci(tester);
    expect(find.text('Vencidos'), findsOneWidget);
    expect(find.text('Pagar'), findsWidgets);
  });

  testWidgets('Novo lançamento em Início e Mês abre direto o formulário',
      (tester) async {
    includeOverdue = true;
    requests.clear();
    addTearDown(() => includeOverdue = false);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(
        theme: OriaTheme.light(), home: const ShellScreen(house: house)));
    final button = find.byType(FloatingActionButton);
    final add =
        find.descendant(of: button, matching: find.text('Novo lançamento'));
    for (final (width, scale) in [(320.0, 2.0), (390.0, 1.0), (1280.0, 1.0)]) {
      tester.view.physicalSize = Size(width, 812);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpAndSettle();
      final bounds = tester.getRect(button);
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(width));
      expect(bounds.height, greaterThanOrEqualTo(48));
      expect(tester.getRect(add).width, lessThan(bounds.width));
      expect(tester.takeException(), isNull);
    }
    expect(add, findsOneWidget);
    expect(
        find.descendant(of: button, matching: find.byType(Icon)), findsNothing);
    expect(find.bySemanticsLabel('Novo lançamento'), findsOneWidget);
    expect(find.text('Vinci'), findsNothing);
    expect(find.byKey(const ValueKey('vinci-overdue')), findsNothing);
    expect(
        requests.where((request) =>
            request.url.queryParameters['or']?.contains('due_date.lt') == true),
        isEmpty);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byType(EntryFormScreen), findsOneWidget);
    expect(find.byType(VinciScreen), findsNothing);
    expect(find.text('Falar com o Vinci'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(ShellNavigation), matching: find.text('Mês')));
    await tester.pumpAndSettle();
    expect(add, findsOneWidget);
    expect(
        find.descendant(of: button, matching: find.byType(Icon)), findsNothing);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byType(EntryFormScreen), findsOneWidget);
  });

  testWidgets('tocar no valor da Agenda abre o lançamento certo para editar',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: OriaTheme.light(), home: const ShellScreen(house: house)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Agenda do mês'), 280,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Todos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Todos'));
    await tester.pumpAndSettle();

    for (final (id, amount) in [('ci', 1730.0), ('cp', 331.0)]) {
      final title = find.text('Lançamento de teste $id');
      await tester.ensureVisible(title);
      await tester.pumpAndSettle();
      final tile = find.ancestor(of: title, matching: find.byType(InkWell));
      final value =
          find.descendant(of: tile, matching: find.text(money(amount)));
      expect(value, findsOneWidget);
      await tester.tap(value);
      await tester.pumpAndSettle();
      final form = tester.widget<EntryFormScreen>(find.byType(EntryFormScreen));
      expect(form.entry?.id, id);
      expect(form.entry?.amount, amount);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Metas abre o formulário existente pelo FAB Nova meta',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: OriaTheme.light(), home: const ShellScreen(house: house)));
    await tester.pumpAndSettle();
    final nav = find.byType(ShellNavigation);
    await tester.tap(find.descendant(of: nav, matching: find.text('Metas')));
    await tester.pumpAndSettle();
    final button = find.byType(FloatingActionButton);
    final action =
        find.descendant(of: button, matching: find.text('Nova meta'));
    expect(action, findsOneWidget);
    expect(find.text('Nova meta'), findsOneWidget);
    expect(
        find.descendant(of: button, matching: find.byType(Icon)), findsNothing);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Salvar meta'), findsOneWidget);
    Navigator.of(tester.element(find.text('Salvar meta'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: nav, matching: find.text('Início')));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  testWidgets('Novo Cartão funciona com a lista vazia e após o cadastro',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 812);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(createdCards.clear);
    await tester.pumpWidget(MaterialApp(
        theme: OriaTheme.light(), home: const ShellScreen(house: house)));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(ShellNavigation), matching: find.text('Cartões')));
    await tester.pumpAndSettle();

    final fab = find.byType(FloatingActionButton);
    final action = find.descendant(of: fab, matching: find.text('Novo Cartão'));
    expect(find.text('Nenhum cartão cadastrado'), findsOneWidget);
    expect(find.byTooltip('Novo cartão'), findsNothing);
    expect(find.descendant(of: fab, matching: find.byType(Icon)), findsNothing);
    expect(find.bySemanticsLabel('Novo Cartão'), findsOneWidget);
    for (final (width, scale) in [(320.0, 2.0), (1280.0, 1.0), (390.0, 1.0)]) {
      tester.view.physicalSize = Size(width, 812);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpAndSettle();
      final bounds = tester.getRect(fab);
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(width));
      expect(bounds.height, greaterThanOrEqualTo(48));
      expect(tester.getRect(action).width, lessThan(bounds.width));
    }

    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.text('Novo cartão'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Cartão de teste');
    final save = find.text('Salvar cartão');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(createdCards, hasLength(1));
    expect(createdCards.single['name'], 'Cartão de teste');
    expect(find.text('Cartão de teste'), findsOneWidget);
    expect(action, findsOneWidget);
    expect(find.byTooltip('Novo cartão'), findsNothing);
    expect(
        tester.getRect(find.text('Abrir fatura')).overlaps(tester.getRect(fab)),
        isFalse);
  });

  testWidgets('corpus de 50 frases do Vinci em casa simulada', (tester) async {
    final corpus = <String>[
      'mercado 150 hoje',
      'paguei 180 de luz',
      'ifood 64,90 ontem',
      'uber 23,50',
      'farmacia 89,90 no cartão',
      'gasolina 200',
      'aluguel 1.800 dia 10',
      'internet 119,90 todo mês',
      'netflix 39,90 mensal',
      'mercdo 85 hoje',
      'recebi 800 do freela',
      'salário 5.800 caiu hoje',
      'vendi o celular por 900',
      'entrou 250 de pix',
      'gorjeta 120',
      'parcelei um tênis de 600 em 3x no cartão',
      'tv 2.400 em 12 vezes',
      'academia 99 todo mês',
      'jantar 120 dividido',
      'mercado 300 metade',
      'rachar a pizza de 90',
      'paguei a conta de água 140 dividido com a casa',
      'paguei a luz',
      'transferi 200',
      'mercado',
      '150',
      'carro 300',
      'comprei um negócio de 75',
      'qual meu saldo',
      'quanto falta pagar',
      'o que vence essa semana',
      'o que vence hoje',
      'maiores gastos do mês',
      'quanto gastei com mercado',
      'posso gastar 200',
      'simular 600 em 3 parcelas',
      'quanto já paguei esse mês',
      'como tá a meta',
      'fatura do cartão',
      'mês passado gastei quanto',
      'não, foi 180',
      'troca para o cartão',
      'na verdade é receita',
      'muda a categoria para Casa',
      'cancela isso',
      'desfaz o último',
      'o que tá sem categoria',
      'tem duplicado aí',
      'quais assinaturas eu tenho',
      'prepara o próximo mês',
    ];
    final amounts = <double>[
      150,
      180,
      64.90,
      23.50,
      89.90,
      200,
      1800,
      119.90,
      39.90,
      85,
      800,
      5800,
      900,
      250,
      120,
      600,
      2400,
      99,
      120,
      300,
      90,
      140,
      180,
      200,
      50,
      150,
      300,
      75
    ];
    final close = find.byType(VinciScreen);
    final row = find.byType(TextField);
    VinciMessage latest() =>
        tester.widget<VinciScreen>(close).conversation.last;
    Future<void> submit(String phrase) async {
      await tester.enterText(row, phrase);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
    }

    Future<void> pick(String caption) async {
      final chip = find.widgetWithText(ActionChip, caption);
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }

    includeCard = true;
    groups.clear();
    for (final label in [
      'Mercado',
      'Energia',
      'Restaurantes',
      'Transporte',
      'Farmácia',
      'Combustível',
      'Aluguel',
      'Internet',
      'Netflix',
      'Tênis',
      'Tv',
      'Academia',
      'Pizza',
      'Conta de água',
      'Casa'
    ]) {
      groups.add({
        'id': label,
        'house_id': house.id,
        'name': label,
        'kind': 'expense'
      });
    }
    addTearDown(() {
      groups.clear();
      includeCard = false;
    });
    for (final (index, phrase) in corpus.indexed) {
      final number = index + 1;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(MaterialApp(
          theme: OriaTheme.light(),
          home: const ShellScreen(house: house, vinciEnabled: true)));
      await tester.pumpAndSettle();
      await openVinci(tester);
      requests.clear();
      if (number >= 41 && number <= 45) await submit('mercado 150 hoje');
      if (number == 46) {
        tester.widget<VinciScreen>(close).conversation.add(const VinciMessage(
              'Lançamento de teste',
              receipts: [(id: 'test-entry', updatedAt: 'test-version')],
              actionDescription: 'Mercado 150',
            ));
      }
      await submit(phrase);
      final question =
          latest().draft == null ? latest().text.replaceAll('\n', ' ') : '';
      var extra = 0;
      final correction =
          {23: '180', 25: '50', 26: 'Mercado', 28: 'Mercado'}[number];
      if (correction != null) {
        await submit(correction);
        extra++;
      }
      if (number == 24) {
        await pick('Entrou');
        extra++;
      }
      if (latest().choices.any((choice) => choice.label == 'Sim')) {
        await pick(number == 10 ? 'Sim' : 'Não');
        extra++;
      }
      var result = latest().text.replaceAll('\n', ' ');
      if (number <= 28) {
        final draft = latest().draft;
        expect(draft, isNotNull, reason: '$number $phrase: $result');
        expect(draft!.entry.amount, amounts[index], reason: phrase);
        expect(
            draft.entry.isIncome, number >= 11 && number <= 15 || number == 24,
            reason: phrase);
        if (number == 10) expect(draft.entry.title, 'Mercado');
        if (number == 11) expect(draft.entry.title, 'Freela');
        if (number == 16) {
          expect(draft.entry.title, 'Tênis');
          expect(draft.entry.installmentCount, 3);
        }
        if (number == 17) expect(draft.entry.installmentCount, 12);
        if (number == 22) expect(draft.entry.title, 'Conta de água');
        if (number == 27) expect(question, contains('Quer que eu crie?'));
        if (number >= 19 && number <= 22)
          expect(draft.entry.splitEqually, isTrue);
      } else if (number == 41) {
        expect(latest().draft?.entry.amount, 180);
      } else if (number == 42) {
        expect(latest().draft?.entry.matchingCardIds, {'card-test'});
      } else if (number == 43) {
        expect(latest().draft?.entry.isIncome, isTrue);
      } else if (number == 44) {
        expect(latest().draft?.groupId, 'Casa');
      } else if (number == 45) {
        expect(latest().text, contains('pausado'));
        await pick('Retomar');
        expect(latest().draft!.entry.amount, 150);
        extra++;
      } else if (number == 46) {
        expect(find.text('Desfazer este registro?'), findsOneWidget);
        result = 'Confirmação para desfazer';
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
      } else {
        expect(latest().draft, isNull);
        expect(latest().reviewPhrase, isNull);
      }
      expect(
          requests.where((request) =>
              ['POST', 'PATCH', 'DELETE'].contains(request.method) &&
              request.url.path.endsWith('/entries')),
          isEmpty,
          reason: phrase);
      debugPrintSynchronously(
          'VINCI_CORPUS|$number|$phrase|$question|$extra|$result');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Vinci só desfaz após confirmação e usa os recibos criados',
      (tester) async {
    const receipt = (id: 'fixture-entry', updatedAt: '2026-12-13T12:00:00Z');
    var undoCalls = 0;
    await tester.pumpWidget(MaterialApp(
        home: VinciScreen(
      houseName: 'Casa de teste',
      month: current,
      conversation: [
        VinciMessage('Lançamento salvo.',
            receipts: const [receipt],
            actionDescription: 'jantar 120 dividido',
            actionTime: DateTime(2026, 12, 13))
      ],
      suggestions: const [],
      onAsk: (_) async => const VinciMessage('Teste'),
      onReview: (_, __, ___) async => null,
      onUndo: (rows) async {
        undoCalls++;
        expect(rows, [receipt]);
        return 1;
      },
      onNavigate: (_, __) {},
    )));
    final action = find.widgetWithText(TextButton, 'Desfazer');
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(undoCalls, 0);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(undoCalls, 0);
    await tester.tap(action);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Desfazer'));
    await tester.pumpAndSettle();
    expect(undoCalls, 1);
    expect(find.text('Desfeito. Removi 1 lançamento(s).'), findsOneWidget);
  });

  testWidgets(
      'Análise vazia funciona no escuro e abas ampliadas usam duas linhas',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 760);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    OriaTheme.usePalette(Brightness.dark);
    addTearDown(() => OriaTheme.usePalette(Brightness.light));
    var added = false;
    await tester.pumpWidget(MaterialApp(
      theme: OriaTheme.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(2)),
        child: child!,
      ),
      home: Scaffold(
        bottomNavigationBar:
            ShellNavigation(selectedIndex: 4, onSelected: (_) {}),
        body: ReportsScreen(
            house: house,
            month: empty,
            groups: const [],
            onMonthChanged: (_) {},
            onAdd: () => added = true,
            loadHistory: (_, __) async => []),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    final nav = find.byType(ShellNavigation);
    for (final label in [
      'Início',
      'Mês',
      'Cartões',
      'Metas',
      'Análise',
      'Ajustes'
    ]) {
      expect(
          find.descendant(of: nav, matching: find.text(label)), findsOneWidget);
    }
    await tester.scrollUntilVisible(find.text('Adicionar lançamento'), 140);
    expect(find.text('Este mês ainda não tem lançamentos'), findsOneWidget);
    expect(find.text('Planejamento em seis meses'), findsNothing);
    await tester.ensureVisible(find.text('Adicionar lançamento'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Adicionar lançamento'));
    expect(added, isTrue);
    expect(tester.takeException(), isNull);
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oria/core/formatters.dart';
import 'package:oria/models/card_billing_cycle.dart';
import 'package:oria/models/entry_group.dart';
import 'package:oria/models/entry.dart';
import 'package:oria/widgets/entry_tile.dart';
import 'package:oria/models/house.dart';
import 'package:oria/models/oria_card.dart';
import 'package:oria/screens/entry_form_screen.dart';
import 'package:oria/services/entry_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const cardRow = {
    'id': 'nubank',
    'house_id': 'house',
    'name': 'Nubank',
    'owner_name': 'Casa',
    'closing_day': 1,
    'due_day': 10,
    'is_active': true,
  };
  final submissions = <Map<String, dynamic>>[];
  final batches = <List<dynamic>>[];
  var useRecurrenceFixture = false;
  final deletions = <Uri>[];
  Map<String, dynamic> installment(String id, String month) => {
        'id': id,
        'house_id': 'house',
        'title': 'Compra parcelada',
        'amount': 50,
        'type': 'expense',
        'status': 'pending',
        'competence_month': month,
        'installment_series_id': 'series',
      };
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('pt_BR');
    await Supabase.initialize(
      url: 'https://oria-test.invalid',
      anonKey: 'test',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        persistSession: false,
      ),
      httpClient: MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/entries') && request.method == 'POST') {
          final payload = jsonDecode(request.body);
          if (payload is List) {
            batches.add(payload);
          } else {
            submissions.add(payload as Map<String, dynamic>);
          }
          return http.Response('', 201, request: request);
        }
        var rows = <Map<String, dynamic>>[];
        if (path.endsWith('/entries') &&
            request.url.queryParameters.containsKey('installment_series_id')) {
          rows = [
            installment('one', '2026-12-01'),
            installment('two', '2027-01-01')
          ];
        }
        if (path.endsWith('/entries') && request.method == 'DELETE') {
          deletions.add(request.url);
          rows = request.url.queryParameters['id'] == 'eq.one'
              ? [
                  {'id': 'one'}
                ]
              : [
                  {'id': 'one'},
                  {'id': 'two'}
                ];
        }
        if (path.endsWith('/financial_cards')) rows = [cardRow];
        final offset = request.url.queryParameters['offset'];
        if (useRecurrenceFixture &&
            path.endsWith('/entries') &&
            (offset == null || offset == '0')) {
          final previous = request.url.queryParameters['competence_month'] ==
              'eq.2026-12-01';
          Map<String, dynamic> row(String id, String title, bool recurring) => {
                'id': id,
                'house_id': 'house',
                'title': title,
                'amount': 70,
                'type': 'expense',
                'status': 'pending',
                'is_recurring': recurring,
                'competence_month': previous ? '2026-12-01' : '2027-01-01',
              };
          rows = previous
              ? [
                  row('source', 'Conta recorrente', true),
                  row('other', 'Outro recorrente', true)
                ]
              : [row('existing', 'Compra já existente', false)];
        }
        return http.Response(
          jsonEncode(rows),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });

  test('prepara só o recorrente recém-criado mesmo com próximo mês ocupado',
      () async {
    useRecurrenceFixture = true;
    try {
      final service = EntryService();
      Future<int> prepare() => service.generateNextMonth(
            houseId: 'house',
            currentMonth: DateTime(2026, 12),
            sourceEntryId: 'source',
          );
      expect(await prepare(), 1);
      expect(await prepare(), 1);
      expect(batches, hasLength(2));
      expect(batches.first, batches.last);
      expect(batches.first.single, containsPair('title', 'Conta recorrente'));
      expect(
          batches.first.single, containsPair('competence_month', '2027-01-01'));
    } finally {
      useRecurrenceFixture = false;
      batches.clear();
    }
  });

  test('distribui centavos sem perder o total e mantém o cartão', () async {
    final service = EntryService();
    await service.createInstallments(
      requestIds: ['a', 'b', 'c'],
      houseId: 'house',
      groupId: 'market',
      title: 'Compra de teste',
      installmentAmount: 33.33,
      count: 3,
      competenceMonth: DateTime(2026, 12),
      dueDate: DateTime(2026, 12, 10),
      notes: null,
      mode: 'card_invoice',
      cardId: 'nubank',
      remainderCents: 1,
    );
    final rows = batches.single.cast<Map<String, dynamic>>();
    expect(rows.map((row) => row['amount']), [33.34, 33.33, 33.33]);
    expect(rows.map((row) => row['card_id']).toSet(), {'nubank'});
    expect(rows.last['competence_month'], '2027-02-01');
    batches.clear();
  });

  testWidgets('menu da parcela confirma o escopo e exclui somente a escolha',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: EntryTile(
          entry: Entry.fromMap(installment('one', '2026-12-01')),
          onChanged: () async {},
          onTap: () {}),
    )));
    Future<void> openDelete() async {
      await tester.tap(find.byTooltip('Ações'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apagar'));
      await tester.pumpAndSettle();
      expect(find.text('Só esta parcela'), findsOneWidget);
      expect(find.text('Todas as parcelas'), findsOneWidget);
    }

    await openDelete();
    expect(deletions, isEmpty);
    await tester.tap(find.text('Só esta parcela'));
    await tester.pumpAndSettle();
    expect(deletions.single.queryParameters['id'], 'eq.one');
    await openDelete();
    await tester.tap(find.text('Todas as parcelas'));
    await tester.pumpAndSettle();
    expect(deletions.last.queryParameters['house_id'], 'eq.house');
    expect(
        deletions.last.queryParameters['installment_series_id'], 'eq.series');
    expect(deletions.last.queryParameters['id'], contains('two'));
  });

  testWidgets('prévia de texto aplica categoria e divisão e grava uma vez',
      (tester) async {
    submissions.clear();
    await tester.pumpWidget(MaterialApp(
        home: EntryFormScreen(
      house: const House(id: 'house', name: 'Casa de teste', role: 'admin'),
      month: DateTime(2026, 12),
      groups: const [
        EntryGroup(
            id: 'market',
            houseId: 'house',
            name: 'Mercado',
            kind: 'expense',
            color: '#111111',
            sortOrder: 0)
      ],
      initialPhrase: 'mercado 180 no cartão, metade de cada um',
    )));
    await tester.pumpAndSettle();
    expect(find.text('Revise o lançamento'), findsOneWidget);
    expect(submissions, isEmpty);
    await tester.scrollUntilVisible(find.text('Salvar'), 280,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(submissions.single, containsPair('amount', 180));
    expect(submissions.single, containsPair('group_id', 'market'));
    expect(submissions.single, containsPair('card_id', 'nubank'));
    expect(submissions.single['notes'], contains('metade'));
    submissions.clear();
  });

  testWidgets('preenche hoje e todo mês e atualiza o aviso ao desligar',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: EntryFormScreen(
      house: const House(id: 'house', name: 'Casa de teste', role: 'admin'),
      month: DateTime.now(),
      groups: const [],
      initialPhrase: 'conta de luz 230 hoje todo mês',
    )));
    await tester.pumpAndSettle();
    final page = find.byType(Scrollable).first;
    final date = find.widgetWithText(ListTile, 'Data de vencimento');
    await tester.scrollUntilVisible(date, 180, scrollable: page);
    expect(
        find.descendant(
            of: date, matching: find.text(dateLabel(DateTime.now()))),
        findsOneWidget);
    final repeating = find.widgetWithText(SwitchListTile, 'Repetir todo mês');
    await tester.scrollUntilVisible(repeating, 140, scrollable: page);
    await tester.ensureVisible(repeating);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(repeating).value, isTrue);
    await tester.tap(repeating);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(repeating).value, isFalse);
    expect(
        find.text('Este lançamento fica somente neste mês.'), findsOneWidget);
    expect(submissions, isEmpty);
  });

  testWidgets('erro do nome desaparece ao digitar', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: EntryFormScreen(
      house: const House(id: 'house', name: 'Casa de teste', role: 'admin'),
      month: DateTime(2026, 12),
      groups: const [],
      initialMode: 'fixed_expense',
    )));
    await tester.pumpAndSettle();
    final page = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Salvar'), 280, scrollable: page);
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextFormField, 'Nome');
    await tester.scrollUntilVisible(name, -260, scrollable: page);
    expect(find.text('Informe o nome.'), findsOneWidget);
    await tester.enterText(name, 'Conta de teste');
    await tester.pumpAndSettle();
    expect(find.text('Informe o nome.'), findsNothing);
    expect(submissions, isEmpty);
  });

  testWidgets('da frase à fatura, com confirmação e sem duplicar quitação',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return Scaffold(
          body: TextButton(
            onPressed: () {
              Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => EntryFormScreen(
                  house: const House(id: 'house', name: 'Casa', role: 'admin'),
                  month: DateTime(2020, 1),
                  groups: const [
                    EntryGroup(
                      id: 'fuel',
                      houseId: 'house',
                      name: 'Combustível',
                      kind: 'expense',
                      color: '#111111',
                      sortOrder: 1,
                    ),
                  ],
                ),
              ));
            },
            child: const Text('Abrir'),
          ),
        );
      }),
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Novo'), findsOneWidget);

    final phrase =
        find.widgetWithText(TextField, 'Descreva a compra (opcional)');
    await tester.enterText(phrase, 'mercado ');
    await tester.pump();
    final editable = tester.widget<EditableText>(
      find.descendant(of: phrase, matching: find.byType(EditableText)),
    );
    expect(editable.focusNode.hasFocus, isTrue);
    expect(editable.controller.text, 'mercado ');
    await tester.enterText(
        phrase, 'Paguei a fatura anterior do Nubank de 500 reais');
    await tester.tap(find.text('Preencher pela frase'));
    await tester.pumpAndSettle();
    expect(
        find.text(
            'Para marcar uma fatura como paga, abra a fatura na aba Cartões.'),
        findsOneWidget);
    expect(submissions, isEmpty);

    await tester.enterText(phrase, 'Abasteci cinquenta reais no meu Nubank');
    await tester.tap(find.text('Preencher pela frase'));
    await tester.pumpAndSettle();
    expect(find.text('Despesa pronta'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Nubank - Casa'),
      ),
      findsOneWidget,
    );
    expect(submissions, isEmpty);
    final cycle = CardBillingCycle.forPurchase(
        OriaCardModel.fromMap(cardRow), DateTime.now())!;
    expect(find.text('Fatura de ${monthLabel(cycle.month)}'), findsOneWidget);
    await tester.tap(find.text('Registrar despesa'));
    await tester.pumpAndSettle();
    expect(submissions, hasLength(1));
    expect(submissions.single, containsPair('house_id', 'house'));
    expect(submissions.single, containsPair('card_id', 'nubank'));
    expect(submissions.single, containsPair('group_id', 'fuel'));
    expect(submissions.single, containsPair('amount', 50));
    expect(submissions.single,
        containsPair('competence_month', isoDate(cycle.month)));
    expect(submissions.single, containsPair('due_date', isoDate(cycle.due)));
  });
}

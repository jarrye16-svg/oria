import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oria/core/formatters.dart';
import 'package:oria/models/entry.dart';
import 'package:oria/models/entry_group.dart';
import 'package:oria/models/house.dart';
import 'package:oria/screens/category_settings_screen.dart';
import 'package:oria/screens/month_screen.dart';
import 'package:oria/screens/public_share_screen.dart';

// Telas em largura de iPhone, com dados fictícios. Um estouro de layout
// (faixa amarela e preta) faz o teste falhar.
const _house = House(id: 'h1', name: 'Casa Teste', role: 'admin');

const _groups = [
  EntryGroup(
      id: 'g1',
      houseId: 'h1',
      name: 'Entrada',
      kind: 'income',
      color: '#15803D',
      sortOrder: 10),
  EntryGroup(
      id: 'g2',
      houseId: 'h1',
      name: 'Contas e gastos da casa',
      kind: 'expense',
      color: '#1D4ED8',
      sortOrder: 20),
  EntryGroup(
      id: 'g3',
      houseId: 'h1',
      name: 'Vale alimentação',
      kind: 'expense',
      color: '#1D4ED8',
      sortOrder: 30),
];

Entry _entry(String id, String title, double amount, String type, String status,
    String? group,
    {String? mode, String? cardId}) {
  return Entry.fromMap({
    'id': id,
    'house_id': 'h1',
    'group_id': group,
    'title': title,
    'amount': amount,
    'type': type,
    'status': status,
    'competence_month': '2026-12-01',
    'due_date': '2026-12-10',
    'mode': mode,
    'card_id': cardId,
  });
}

Future<void> _phone(WidgetTester tester, double width) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 812);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('Mês não mistura receita e gasto no total de um grupo',
      (tester) async {
    await _phone(tester, 320);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: MonthScreen(
      house: _house,
      month: DateTime(2026, 12),
      groups: _groups,
      entries: [
        _entry('a', 'Gorjeta', 250, 'income', 'paid', 'g2'),
        _entry('b', 'Mercado', 700, 'expense', 'pending', 'g2'),
      ],
      loading: false,
      error: null,
      onPreviousMonth: () {},
      onNextMonth: () {},
      onRefresh: () async {},
      onEdit: (_) {},
    ))));
    expect(find.text('Entradas ${money(250)}'), findsOneWidget);
    expect(find.text('Saídas ${money(700)}'), findsOneWidget);
    expect(find.text(money(950)), findsNothing);
  });

  for (final width in [320.0, 375.0]) {
    testWidgets('Mês: busca e filtros cabem e funcionam em ${width.toInt()} px',
        (tester) async {
      await _phone(tester, width);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: MonthScreen(
            house: _house,
            month: DateTime(2026, 12),
            groups: _groups,
            entries: [
              _entry('1', 'Salário fictício', 3000, 'income', 'paid', 'g1'),
              _entry('2', 'Conta de luz', 150, 'expense', 'pending', 'g2'),
              _entry('3', 'Mercado', 420.5, 'expense', 'paid', 'g2'),
            ],
            loading: false,
            error: null,
            onPreviousMonth: () {},
            onNextMonth: () {},
            onRefresh: () async {},
            onEdit: (_) {},
          ),
        ),
      ));

      expect(find.text('Buscar por nome ou valor'), findsOneWidget);
      expect(find.text('Pendentes'), findsOneWidget);
      expect(find.text('VISÃO DO MÊS'), findsNothing);
      expect(find.text('Fechamento mensal'), findsNothing);

      await tester.tap(find.text('Entradas'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('1 de 3 lançamento'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('1 de 3 lançamento'), findsOneWidget);

      await tester.ensureVisible(find.text('Saídas'));
      await tester.tap(find.text('Saídas'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('2 de 3 lançamento'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('2 de 3 lançamento'), findsOneWidget);

      await tester.ensureVisible(find.text('Todos').first);
      await tester.tap(find.text('Todos').first);
      await tester.pumpAndSettle();
      // Os filtros ocupam boa parte da primeira tela do celular, então os
      // lançamentos aparecem depois da rolagem (como em uso real).
      await tester.scrollUntilVisible(
        find.text('Conta de luz'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Conta de luz'), findsOneWidget);
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, '150');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Conta de luz'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Conta de luz'), findsOneWidget);
      expect(find.text('Mercado'), findsNothing);
      await tester.scrollUntilVisible(
        find.textContaining('1 de 3 lançamento'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('1 de 3 lançamento'), findsOneWidget);

      await tester.ensureVisible(find.text('Limpar filtros').first);
      await tester.tap(find.text('Limpar filtros').first);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, 260));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pagos'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Mercado'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Conta de luz'), findsNothing);
      expect(find.text('Mercado'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Mês mostra lançamento sem categoria em ${width.toInt()} px',
        (tester) async {
      await _phone(tester, width);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: MonthScreen(
            house: _house,
            month: DateTime(2027, 4),
            groups: _groups,
            entries: [
              _entry('orphan', 'Celular fictício', 290, 'expense', 'pending',
                  null),
              _entry('card-purchase', 'Compra fictícia do cartão', 150,
                  'expense', 'pending', 'g2',
                  mode: 'card_invoice', cardId: 'card-id-ficticio'),
            ],
            loading: false,
            error: null,
            onPreviousMonth: () {},
            onNextMonth: () {},
            onRefresh: () async {},
            onEdit: (_) {},
          ),
        ),
      ));
      await tester.scrollUntilVisible(
        find.text('Celular fictício'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Sem grupo'), findsOneWidget);
      expect(find.text('Celular fictício'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Compra fictícia do cartão'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Compra fictícia do cartão'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Categorias: títulos legíveis em ${width.toInt()} px',
        (tester) async {
      await _phone(tester, width);
      await tester.pumpWidget(MaterialApp(
        home: CategorySettingsScreen(
          house: _house,
          groups: _groups,
          onChanged: () async {},
        ),
      ));
      await tester.pump();
      expect(find.text('Contas e gastos'), findsOneWidget);
      expect(find.text('Nova categoria'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byTooltip('Apagar Vale alimentação'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byTooltip('Apagar Vale alimentação'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Compartilhar cabe em ${width.toInt()} px', (tester) async {
      await _phone(tester, width);
      await tester.pumpWidget(const MaterialApp(home: PublicShareScreen()));
      await tester.pump();
      expect(find.text('Convide alguém para usar o Ovinci'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

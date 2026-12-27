import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oria/core/formatters.dart';
import 'package:oria/models/entry.dart';
import 'package:oria/models/house.dart';
import 'package:oria/screens/dashboard_screen.dart';
import 'package:oria/widgets/summary_card.dart';
import 'package:oria/screens/expense_entries_screen.dart';

void main() {
  String? selected;
  final month = DateTime(2026, 1);
  setUpAll(() => initializeDateFormatting('pt_BR'));

  Entry entry(String id, double amount, String type, String status,
      {String? card}) {
    return Entry.fromMap({
      'id': id,
      'house_id': 'house',
      'title': id,
      'amount': amount,
      'type': type,
      'status': status,
      'competence_month': '2026-01-01',
      'card_id': card,
      'mode': card == null ? null : 'card_invoice',
    });
  }

  testWidgets('Resumo conta cada despesa uma vez e separa previsto de pago',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 720);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DashboardScreen(
          house: const House(id: 'house', name: 'Casa', role: 'admin'),
          month: month,
          groups: const [],
          entries: [
            entry('Salário', 2000, 'income', 'paid'),
            entry('Entrada prevista', 500, 'income', 'pending'),
            entry('Conta', 300, 'expense', 'paid'),
            entry('Cartão pago', 200, 'expense', 'paid', card: 'cartao'),
            entry('Cartão em aberto', 100, 'expense', 'pending',
                card: 'cartao'),
            entry('Conta ignorada', 900, 'expense', 'ignored'),
            entry('Conta cancelada', 700, 'expense', 'canceled'),
          ],
          loading: false,
          error: null,
          goalContributions: 0,
          onPreviousMonth: () {},
          onNextMonth: () {},
          onRefresh: () async {},
          onAdd: () {},
          onEdit: (_) {},
          onOpenMode: (mode) => selected = mode,
          onAddForMode: (_) {},
        ),
      ),
    ));

    expect(find.byTooltip('Atualizar painel'), findsNothing);

    final cards = {
      for (final card
          in tester.widgetList<SummaryCard>(find.byType(SummaryCard)))
        card.title: card.value,
    };
    expect(cards, {
      'Entradas': money(2500),
      'Saídas': money(600),
      'Pago no mês': money(500),
      'Saldo previsto': money(1900),
    });
    await tester.ensureVisible(find.text('Saídas'));
    await tester.tap(find.text('Saídas'));
    expect(selected, '__expenses__');
    expect(find.text('Progresso dos pagamentos'), findsNothing);
    final dashboard =
        tester.widget<DashboardScreen>(find.byType(DashboardScreen));
    for (final paid in [false, true]) {
      await tester.pumpWidget(MaterialApp(
          home: ExpenseEntriesScreen(
        paidOnly: paid,
        house: dashboard.house,
        month: month,
        entries: dashboard.entries,
        groups: const [],
        onRefresh: () async {},
        onPreviousMonth: () {},
        onNextMonth: () {},
        onEdit: (_) async {},
      )));
      await tester.pumpAndSettle();
      expect(find.text(money(paid ? 500 : 600)), findsOneWidget);
      expect(find.text(paid ? '2 despesas' : '3 despesas'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'Agenda prioriza vencimentos e permite consultar os demais registros',
      (t) async {
    Entry bill(String id, String status, String? due) => Entry.fromMap({
          'id': id,
          'title': id,
          'house_id': 'house',
          'type': 'expense',
          'status': status,
          'amount': 10,
          'competence_month': '2026-01-01',
          'due_date': due,
        });
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DashboardScreen(
      house: const House(id: 'house', name: 'Casa', role: 'admin'),
      month: month,
      groups: const [],
      entries: [
        bill('Sem data', 'pending', null),
        bill('Água', 'partial', '2026-01-09'),
        bill('Luz', 'pending', '2026-01-02'),
        bill('Quitada', 'paid', '2026-01-01')
      ],
      loading: false,
      error: null,
      goalContributions: 0,
      onPreviousMonth: () {},
      onNextMonth: () {},
      onRefresh: () async {},
      onAdd: () {},
      onEdit: (_) {},
      onOpenMode: (_) {},
      onAddForMode: (_) {},
    ))));
    await t.scrollUntilVisible(find.text('A pagar'), 300,
        scrollable: find.byType(Scrollable).first);
    await t.scrollUntilVisible(find.text('Sem data'), 150,
        scrollable: find.byType(Scrollable).first);
    expect(t.getTopLeft(find.text('Luz')).dy,
        lessThan(t.getTopLeft(find.text('Água')).dy));
    expect(t.getTopLeft(find.text('Água')).dy,
        lessThan(t.getTopLeft(find.text('Sem data')).dy));
    expect(find.text('Quitada'), findsNothing);
    await t.ensureVisible(find.text('Todos'));
    await t.pumpAndSettle();
    await t.tap(find.text('Todos'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Quitada'), 140,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Quitada'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('Falha de rede não vira saldo zero e permite tentar novamente',
      (t) async {
    var retries = 0;
    Widget home(bool loading, String? error) => MaterialApp(
        home: Scaffold(
            body: DashboardScreen(
                house: const House(id: 'h', name: 'Família', role: 'admin'),
                month: month,
                groups: const [],
                entries: const [],
                loading: loading,
                error: error,
                goalContributions: 0,
                onPreviousMonth: () {},
                onNextMonth: () {},
                onRefresh: () async {
                  retries++;
                },
                onAdd: () {},
                onEdit: (_) {},
                onOpenMode: (_) {},
                onAddForMode: (_) {})));
    await t.pumpWidget(home(true, null));
    expect(find.byType(SummaryCard), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    // Carregando sem dados: aviso claro, não tela vazia.
    expect(find.textContaining('Carregando'), findsOneWidget);
    await t.pumpWidget(home(false, 'Falha na consulta'));
    expect(find.text(money(0)), findsNothing);
    await t.tap(find.text('Tentar novamente'));
    expect(retries, 1);
    await t.pumpWidget(home(false, null));
    expect(find.text(money(0)), findsWidgets);
  });
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oria/core/formatters.dart';
import 'package:oria/models/entry.dart';
import 'package:oria/models/house.dart';
import 'package:oria/screens/reports_screen.dart';

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets(
      'Maiores gastos fica restrito a despesas mesmo em categoria mista',
      (tester) async {
    Entry row(String id, String title, String type, int amount) =>
        Entry.fromMap({
          'id': id,
          'house_id': 'fake',
          'title': title,
          'type': type,
          'amount': amount,
          'status': 'pending',
          'competence_month': '2026-12-01',
          'group_id': 'casa',
        });
    await tester.pumpWidget(MaterialApp(
        home: ReportsScreen(
      house: const House(id: 'fake', name: 'Casa de exemplo', role: 'admin'),
      month: DateTime(2026, 12),
      groups: const [],
      loadHistory: (_, __) async => [
        row('1', 'Gorjeta fictícia', 'income', 950),
        row('2', 'Mercado fictício', 'expense', 700),
      ],
    )));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Maiores gastos'), 350,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Mercado fictício'), findsOneWidget);
    expect(find.text('Gorjeta fictícia'), findsNothing);
  });

  testWidgets(
      'Troca de ano, falha e resposta atrasada preservam o mês escolhido',
      (tester) async {
    final requests = <Completer<List<Entry>>>[];
    final months = <DateTime>[];
    await tester.pumpWidget(MaterialApp(
        home: ReportsScreen(
      house: const House(id: 'fake', name: 'Casa de exemplo', role: 'admin'),
      month: DateTime(2026, 12),
      groups: const [],
      loadHistory: (house, month) {
        expect(house, 'fake');
        months.add(month);
        requests.add(Completer<List<Entry>>());
        return requests.last.future;
      },
    )));
    expect(find.text('—'), findsOneWidget);
    await tester.tap(find.byTooltip('Próximo mês'));
    await tester.pump();
    expect(months, [DateTime(2026, 12), DateTime(2027, 1)]);
    requests[1].completeError(StateError('sem rede'));
    await tester.pump();
    requests[0].complete([]);
    await tester.pump();
    expect(find.text('Tentar novamente'), findsOneWidget);
    expect(find.text(money(0)), findsNothing);
    await tester.tap(find.text('Tentar novamente'));
    await tester.pump();
    expect(months.last, DateTime(2027, 1));
    requests.last.complete([
      Entry.fromMap({
        'id': '1',
        'house_id': 'fake',
        'title': 'Receita fictícia',
        'type': 'income',
        'amount': 120.05,
        'status': 'pending',
        'competence_month': '2027-01-01',
      })
    ]);
    await tester.pumpAndSettle();
    expect(find.text(money(120.05)), findsWidgets);
    expect(find.text('Tentar novamente'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

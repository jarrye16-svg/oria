import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oria/models/entry.dart';
import 'package:oria/widgets/house_attention.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('desligar vencimentos remove alertas e não cruza casas',
      (tester) async {
    await tester.runAsync(() => initializeDateFormatting('pt_BR'));
    SharedPreferences.setMockInitialValues({});
    final now = DateTime.now();
    Entry bill(String id, String house, {bool hasDate = true}) => Entry(
          id: id,
          houseId: house,
          groupId: null,
          title: 'Conta $id',
          amount: 50,
          type: 'expense',
          status: 'pending',
          competenceMonth: DateTime(now.year, now.month),
          dueDate: hasDate ? DateTime(now.year, now.month, now.day) : null,
          responsible: null,
          notes: null,
          isRecurring: false,
          paidAt: null,
          mode: 'fixed_expense',
          cardId: null,
          goalId: null,
        );
    Entry? selected;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListView(children: [
      HouseAttention(
          houseId: 'local',
          userId: 'member',
          month: now,
          entries: [
            bill('certa', 'local'),
            bill('externa', 'other'),
            bill('sem data', 'local', hasDate: false)
          ],
          history: const [],
          groups: const [],
          cards: const [],
          goals: const [],
          onPay: (entry) => selected = entry,
          onEntry: (entry) => selected = entry,
          onInvoice: (_, __) {},
          onGoals: () {},
          onReports: () {}),
    ]))));
    await tester.pumpAndSettle();
    expect(find.text('Conta certa'), findsOneWidget);
    expect(find.text('Conta externa'), findsNothing);
    await tester.tap(find.text('Pagar'));
    expect(selected?.id, 'certa');
    await tester.tap(find.text('Definir data'));
    expect(selected?.id, 'sem data');

    await tester.tap(find.byTooltip('Configurar alertas do Vinci'));
    await tester.pumpAndSettle();
    final toggle = find.widgetWithText(SwitchListTile, HomeAlert.bills.label);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(find.text('Conta certa'), findsNothing);
    expect(find.text('Saldo após pagar tudo'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('oria.home.alert.member.local.bills'), isFalse);
    expect(prefs.getBool('oria.home.alert.member.other.bills'), isNull);
  });
}

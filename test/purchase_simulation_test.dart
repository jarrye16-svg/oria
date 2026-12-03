import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oria/core/formatters.dart';
import 'package:oria/screens/purchase_simulation.dart';

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));
  test('parcelas conservam centavos', () {
    for (var n = 1; n <= 12; n++) {
      for (final amount in [12, 101, 9999, 999999999999]) {
        final parts = purchaseInstallments(amount, n);
        expect(parts.reduce((a, b) => a + b), amount);
        expect(parts.first - parts.last, lessThanOrEqualTo(1));
      }
    }
    expect(() => purchaseInstallments(1, 2), throwsArgumentError);
  });
  testWidgets('compra à vista, parcelamento e virada do ano', (t) async {
    await t.pumpWidget(MaterialApp(
        home:
            PurchaseSimulation(month: DateTime(2026, 12), plannedBalance: 50)));
    await t.enterText(find.byType(TextField), '100,01');
    await t.pump();
    expect(find.text(money(-50.01)), findsOneWidget);
    await t.tap(find.text('À vista'));
    await t.pumpAndSettle();
    await t.tap(find.text('3 parcelas sem juros').last);
    await t.pumpAndSettle();
    expect(find.text(money(16.66)), findsOneWidget);
    await t.tap(find.text('Ver parcelas por mês'));
    await t.pumpAndSettle();
    expect(find.text('Janeiro 2027'), findsOneWidget);
    await t.enterText(find.byType(TextField), '0,01');
    await t.pump();
    expect(find.text('Previsão do mês com a compra'), findsNothing);
  });
}

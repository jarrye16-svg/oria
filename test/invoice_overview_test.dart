import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oria/models/entry.dart';
import 'package:oria/models/oria_card.dart';
import 'package:oria/models/invoice_overview.dart';
import 'package:oria/screens/cards_screen.dart';

final month = DateTime(2027, 1);
OriaCardModel card([String name = 'Nubank', int day = 10]) =>
    OriaCardModel.fromMap({
      'id': 'c',
      'house_id': 'h',
      'owner_name': 'Ana',
      'name': name,
      'due_day': day,
      'closing_day': 28
    });
Entry item(String status, [Map<String, dynamic> extra = const {}]) =>
    Entry.fromMap({
      'id': 'i',
      'title': 'Compra',
      'house_id': 'h',
      'card_id': 'c',
      'type': 'expense',
      'status': status,
      'competence_month': '2027-01-01',
      'amount': 680.49,
      ...extra
    });
Widget tile(String name, String status, VoidCallback open) => InvoiceTile(
    card: card(name),
    invoice: InvoiceOverview(card(name), month, [
      item('paid', {'amount': 300}),
      item(status)
    ]),
    onOpenInvoiceDetails: open,
    onEditCard: () {},
    onDeleteCard: () {});

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));
  test('Only active items from this household, card and month count', () {
    final x = InvoiceOverview(card(), month, [
      item('paid', {'amount': 300}),
      item('pending'),
      item('ignored'),
      item('canceled'),
      item('pending', {'house_id': 'other'}),
      item('paid', {'card_id': 'x'}),
      item('paid', {'competence_month': '2026-01-01'})
    ]);
    expect(x.totalCents, 98049);
    expect(x.remaining, 68049);
    expect(x.closing, DateTime(2026, 12, 28));
  });
  test('Payment uncertainty and varied due dates stay explicit', () {
    final x = InvoiceOverview(card(), month, [
      item('partial'),
      item('paid', {'due_date': '2027-01-12'})
    ]);
    expect(x.remaining, isNull);
    expect(x.multipleDates, isTrue);
    expect(x.settled, isFalse);
    final empty = InvoiceOverview(card('Inter', 31), DateTime(2028, 2), []);
    expect(empty.due, DateTime(2028, 2, 29));
    expect(empty.settled, isFalse);
    expect(InvoiceOverview(card(), month, [item('paid')]).settled, isTrue);
  });
  testWidgets('Compact invoice opens by tapping its status', (t) async {
    bool opened = false;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
                width: 300,
                child: tile('Neon', 'partial', () => opened = true)))));
    await t.tap(find.text('Pagamento parcial'));
    expect(opened, isTrue);
    expect(t.takeException(), isNull);
  });
}

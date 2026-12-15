import 'package:flutter_test/flutter_test.dart';
import 'package:oria/core/quick_entry.dart';
import 'package:oria/models/card_billing_cycle.dart';
import 'package:oria/models/oria_card.dart';

OriaCardModel card(int? closing, int? due) => OriaCardModel(
      id: 'card',
      houseId: 'house',
      name: 'Cartão',
      ownerName: 'Casa',
      bankName: '',
      closingDay: closing,
      dueDay: due,
      limitAmount: null,
      isActive: true,
    );

void main() {
  test('compra antes do dia 1 fica na fatura que vai fechar', () {
    final cycle =
        CardBillingCycle.forPurchase(card(1, 10), DateTime(2026, 11, 30))!;
    expect(cycle.closing, DateTime(2026, 12, 1));
    expect(cycle.due, DateTime(2026, 12, 10));
    expect(cycle.month, DateTime(2026, 12));
  });

  test('compra no próprio dia do fechamento entra na fatura seguinte', () {
    final cycle =
        CardBillingCycle.forPurchase(card(1, 10), DateTime(2026, 12, 1, 8))!;
    expect(cycle.closing, DateTime(2027, 1, 1));
    expect(cycle.due, DateTime(2027, 1, 10));
  });

  test('vencimento numericamente anterior ao fechamento fica no mês seguinte',
      () {
    final cycle =
        CardBillingCycle.forPurchase(card(25, 4), DateTime(2026, 12, 22))!;
    expect(cycle.closing, DateTime(2026, 12, 25));
    expect(cycle.month, DateTime(2027, 1));
    expect(cycle.due, DateTime(2027, 1, 4));
  });

  test('ajusta dias fora do mês em fevereiro e considera ano bissexto', () {
    final short =
        CardBillingCycle.forPurchase(card(31, 5), DateTime(2027, 2, 27))!;
    expect(short.closing, DateTime(2027, 2, 28));
    expect(short.due, DateTime(2027, 3, 5));
    final leap =
        CardBillingCycle.forPurchase(card(25, 31), DateTime(2028, 2, 19))!;
    expect(leap.due, DateTime(2028, 2, 29));
  });

  test('sem calendário completo o Ovinci não inventa o ciclo', () {
    final date = DateTime(2026, 12, 1);
    expect(CardBillingCycle.forPurchase(card(null, 10), date), isNull);
    expect(CardBillingCycle.forPurchase(card(1, null), date), isNull);
  });

  test('o lançamento por frase identifica ontem e mantém o nome da compra', () {
    final entry =
        QuickEntry.parse('Gastei 88,90 no mercado ontem e paguei no crédito')!;
    expect(entry.title, 'Mercado');
    expect(entry.amount, 88.90);
    expect(entry.payment, QuickPayment.credit);
    expect(entry.purchaseDayOffset, -1);
  });
}

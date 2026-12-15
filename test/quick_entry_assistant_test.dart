import 'package:flutter_test/flutter_test.dart';
import 'package:oria/core/quick_entry.dart';
import 'package:oria/models/oria_card.dart';

OriaCardModel card(String id, String owner, {bool active = true}) =>
    OriaCardModel(
      id: id,
      houseId: 'home',
      name: 'Nubank $owner',
      ownerName: owner,
      bankName: 'Nubank',
      closingDay: 1,
      dueDay: 10,
      limitAmount: null,
      isActive: active,
    );

void main() {
  test('aceita a frase natural mercado 150 hoje', () {
    final draft = QuickEntry.parse('mercado 150 hoje');
    expect(draft?.title, 'Mercado');
    expect(draft?.amount, 150);
    expect(draft?.purchaseDayOffset, 0);
  });
  final jarrye = card('one', 'Jarrye');
  final second = card('two', 'Maria');

  test('amount in words, named card and fuel category', () {
    final expense = QuickEntry.parse('Abasteci cinquenta reais no meu Nubank',
        cards: [jarrye])!;
    expect(expense.amount, 50);
    expect(expense.title, 'Combustível');
    expect(expense.category, 'Combustível');
    expect(expense.payment, QuickPayment.credit);
    expect(expense.matchingCardIds, {'one'});
  });

  test('recognizes cartão da Inter when the registered name is Banco Inter',
      () {
    final inter = OriaCardModel.fromMap({
      'id': 'inter',
      'house_id': 'home',
      'name': 'Banco Inter',
      'bank_name': 'Banco Inter',
    });
    for (final phrase in [
      'Abasteci cinquenta reais no cartão da Inter',
      'Abasteci cinquenta reais no meu cartão de crédito hoje, no cartão da Inter.',
    ]) {
      final expense = QuickEntry.parse(phrase, cards: [inter])!;
      expect(expense.amount, 50);
      expect(expense.title, 'Combustível');
      expect(expense.matchingCardIds, {'inter'});
      expect(expense.category, 'Combustível');
    }
  });

  test('same brand keeps both candidates and ignores inactive cards', () {
    final expense = QuickEntry.parse(
        'Gastei cinquenta reais e vinte centavos no mercado no Nubank',
        cards: [jarrye, second, card('three', 'Ana', active: false)])!;
    expect(expense.amount, 50.20);
    expect(expense.category, 'Mercado');
    expect(expense.matchingCardIds, {'one', 'two'});
  });

  test('a fully specified card takes precedence over the shorter alias', () {
    final expense = QuickEntry.parse('Gastei 15 no mercado no Nubank Maria',
        cards: [jarrye, second])!;
    expect(expense.title, 'Mercado');
    expect(expense.matchingCardIds, {'two'});
  });

  test('an explicitly mentioned unknown card needs a selection', () {
    final expense = QuickEntry.parse('Gastei 15 no mercado no cartão do Itaú',
        cards: [jarrye])!;
    expect(expense.payment, QuickPayment.credit);
    expect(expense.unnamedCatalogCard, isTrue);
    expect(expense.matchingCardIds, isEmpty);
  });

  test('payment of an existing invoice cannot become a new purchase', () {
    const phrase = 'Paguei a fatura anterior do Nubank de 500 reais';
    expect(QuickEntry.describesInvoicePayment(phrase), isTrue);
    expect(QuickEntry.parse(phrase, cards: [jarrye]), isNull);
  });

  test('ambiguous amounts or ways of paying need clarification', () {
    expect(QuickEntry.parse('Gastei 50 no mercado e 40 no posto'), isNull);
    expect(
        QuickEntry.parse('Deu cinquenta reais no Nubank e no pix',
            cards: [jarrye]),
        isNull);
  });

  test('spoken cents and thousands preserve the amount', () {
    expect(
        QuickEntry.parse('Paguei noventa centavos na farmácia no pix')!.amount,
        .90);
    expect(
        QuickEntry.parse('Paguei mil duzentos e cinquenta reais no pix')!
            .amount,
        1250);
  });
}

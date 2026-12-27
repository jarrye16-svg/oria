import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oria/core/house_assistant.dart';
import 'package:oria/core/formatters.dart';
import 'package:oria/core/household_watch.dart';
import 'package:oria/core/quick_entry.dart';
import 'package:oria/models/entry.dart';
import 'package:oria/models/entry_group.dart';

Entry expense(String id, double amount, DateTime month,
        {String house = 'test-house',
        String? mode,
        bool recurring = false,
        String? series}) =>
    Entry(
      id: id,
      houseId: house,
      groupId: 'market',
      title: 'Mercado',
      amount: amount,
      type: 'expense',
      status: 'pending',
      competenceMonth: month,
      dueDate: null,
      responsible: null,
      notes: null,
      isRecurring: recurring,
      paidAt: null,
      mode: mode,
      cardId: null,
      goalId: null,
      installmentSeriesId: series,
    );

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));
  test('frase de cartão e divisão mantém o total original', () {
    final result =
        QuickEntry.parse('mercado 180 no cartão, metade de cada um')!;
    expect(result.amount, 180);
    expect(result.category, 'Mercado');
    expect(result.title, 'Mercado');
    expect(result.payment, QuickPayment.credit);
    expect(result.splitEqually, isTrue);
  });

  test('Vinci entende divisão curta, hoje e recorrência', () {
    expect(QuickEntry.parse('jantar 120 dividido')!.splitEqually, isTrue);
    expect(QuickEntry.parse('pizza 80 metade')!.splitEqually, isTrue);
    final item = QuickEntry.parse('conta de luz 230 hoje todo mês')!;
    expect(item.title, 'Conta de luz');
    expect(item.dueToday, isTrue);
    expect(item.recurring, isTrue);
  });

  test('três simulações retiram o valor ou primeira parcela, sem lançar', () {
    final month = DateTime(2026, 12);
    final rows = [
      expense('fixture', 100, month),
      expense('income', 1000, month, mode: 'income')
    ];
    for (final phrase in [
      'se eu gastar 200, quanto sobra?',
      'posso gastar 200?',
      'simular 600 em 3 parcelas'
    ]) {
      expect(isHouseQuestion(phrase), isTrue);
      expect(
          answerHouseQuestion(
              question: phrase,
              houseId: 'test-house',
              month: month,
              entries: rows,
              groups: const []),
          startsWith(money(700)));
    }
  });

  test('valor, data, vencimento e parcelas são interpretados separadamente',
      () {
    final bill = QuickEntry.parse('conta de luz 230 vence dia 15')!;
    expect(bill.amount, 230);
    expect(bill.category, 'Energia');
    expect(bill.dueDate(DateTime(2026, 12)), DateTime(2026, 12, 15));
    final income = QuickEntry.parse('recebi 3.000 hoje')!;
    expect(income.isIncome, isTrue);
    expect(income.amount, 3000);
    expect(income.hasPurchaseDate, isTrue);
    final installment = QuickEntry.parse('comprei uma cadeira em 12x de 200')!;
    expect(installment.installmentCount, 12);
    expect(installment.amount, 200);
    expect(installment.perInstallment, isTrue);
    expect(
        QuickEntry.parse('conta 120 vence dia 30')!.dueDate(DateTime(2027, 2)),
        isNull);
    expect(QuickEntry.parse('paguei a fatura de 500'), isNull);
  });

  test('consulta soma somente despesas da casa e do mês', () {
    final month = DateTime(2026, 12, 1);
    final expenseThisMonth = expense('one', 180, month);
    final legacyIncome = expense('legacy', 500, month, mode: 'income');
    expect(legacyIncome.isExpense, isFalse);
    const group = EntryGroup(
        id: 'market',
        houseId: 'test-house',
        name: 'Mercado',
        kind: 'expense',
        color: '#555555',
        sortOrder: 0);
    String? ask(String question) => answerHouseQuestion(
            question: question,
            houseId: 'test-house',
            month: month,
            groups: const [
              group
            ],
            entries: [
              expenseThisMonth,
              legacyIncome,
              expense('outside', 4000, month, house: 'outside'),
              expense('past', 200, DateTime(2026, 11, 1)),
            ]);
    expect(ask('quanto gastamos de mercado esse mês?'), contains('180,00'));
    expect(ask('quanto sobra se pagarmos tudo?'), contains('320,00'));
    expect(ask('posso comprar em 12x de 200?'), contains('120,00'));
    expect(isHouseQuestion('quanto gastamos de mercado esse mês'), isTrue);
    expect(isHouseQuestion('mercado 180 no cartão'), isFalse);
  });

  test('Vigia usa a recorrência da casa e separa parcelas de assinaturas', () {
    final month = DateTime(2026, 12);
    final watch = HouseholdWatch.fromEntries('test-house', month, [
      expense('one', 80, month, recurring: true),
      expense('two', 80, month, house: 'outside', recurring: true),
      expense('three', 90, month, series: 'series'),
      expense('four', 30, DateTime(2026, 11)),
      expense('five', 30, DateTime(2026, 10)),
    ]);
    expect(watch.subscriptionTotal, 0);
    expect(watch.recurringBills.single.id, 'one');
    expect(watch.installments.single.id, 'three');
    expect(watch.categoriesAbovePattern['market'], 30);
  });
}

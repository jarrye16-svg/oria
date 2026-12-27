import 'package:flutter_test/flutter_test.dart';
import 'package:oria/core/entry_filter.dart';
import 'package:oria/models/entry.dart';

// Dados fictícios.
Entry _entry(
  String id,
  String title,
  double amount, {
  String type = 'expense',
  String status = 'pending',
  String? groupId = 'g1',
  int day = 10,
  String? notes,
}) {
  return Entry(
    id: id,
    houseId: 'h1',
    groupId: groupId,
    title: title,
    amount: amount,
    type: type,
    status: status,
    competenceMonth: DateTime(2026, 12),
    dueDate: DateTime(2026, 12, day),
    responsible: null,
    notes: notes,
    isRecurring: false,
    paidAt: null,
    mode: null,
    cardId: null,
    goalId: null,
  );
}

void main() {
  final entries = [
    _entry('1', 'Conta de luz', 150, day: 5),
    _entry('2', 'Salário', 3200, type: 'income', status: 'paid', groupId: 'g2', day: 1),
    _entry('3', 'Água', 89.9, status: 'paid', day: 20, notes: 'Sabesp'),
    _entry('4', 'Aluguel', 1234.56, day: 8),
  ];

  test('sem filtro mostra tudo, ordenado por data', () {
    final result = const EntryFilter().apply(entries);
    expect(result.map((e) => e.id), ['2', '1', '4', '3']);
  });

  test('busca por nome ignora acentos e maiúsculas', () {
    expect(const EntryFilter(query: 'agua').apply(entries).single.id, '3');
    expect(const EntryFilter(query: 'SALARIO').apply(entries).single.id, '2');
    expect(const EntryFilter(query: 'sabesp').apply(entries).single.id, '3');
  });

  test('busca por valor em vários formatos', () {
    expect(const EntryFilter(query: '150').apply(entries).single.id, '1');
    expect(const EntryFilter(query: 'R\$ 89,90').apply(entries).single.id, '3');
    expect(const EntryFilter(query: '1.234,56').apply(entries).single.id, '4');
    expect(const EntryFilter(query: '1234,56').apply(entries).single.id, '4');
    expect(const EntryFilter(query: '999').apply(entries), isEmpty);
  });

  test('filtros de tipo, status e grupo', () {
    expect(
      const EntryFilter(type: EntryTypeFilter.income).apply(entries).single.id,
      '2',
    );
    expect(
      const EntryFilter(status: EntryStatusFilter.pending)
          .apply(entries)
          .map((e) => e.id),
      ['1', '4'],
    );
    expect(
      const EntryFilter(groupId: 'g2').apply(entries).single.id,
      '2',
    );
    expect(const EntryFilter(groupId: 'g2').isActive, isTrue);
    expect(const EntryFilter(sort: EntrySort.title).isActive, isFalse);
  });

  test('ordem por maior valor e por nome', () {
    expect(
      const EntryFilter(sort: EntrySort.amountDesc).apply(entries).first.id,
      '2',
    );
    expect(
      const EntryFilter(sort: EntrySort.title).apply(entries).map((e) => e.id),
      ['3', '4', '1', '2'],
    );
  });

  test('limpar grupo mantém os outros filtros', () {
    const filter = EntryFilter(groupId: 'g1', type: EntryTypeFilter.expense);
    final cleared = filter.copyWith(clearGroup: true);
    expect(cleared.groupId, isNull);
    expect(cleared.type, EntryTypeFilter.expense);
  });
}

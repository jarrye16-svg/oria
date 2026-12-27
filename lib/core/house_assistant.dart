import '../models/entry.dart';
import '../models/entry_group.dart';
import 'formatters.dart';
import 'quick_entry.dart';
import 'spoken_money.dart';

bool isHouseQuestion(String text) {
  final input = normalizeCardOwner(text);
  return input.endsWith('?') ||
      RegExp(r'^(?:o que|como|fatura (?:do|da|de)|mes (?:passado|anterior))\b')
          .hasMatch(input) ||
      RegExp(r'^(?:maiores gastos|saldo previsto|gastos por categoria|a vencer)\b')
          .hasMatch(input) ||
      RegExp(r'^(simul\w*|se (?:eu |a gente )?(?:gastar|comprar))\b')
          .hasMatch(input) ||
      RegExp(r'^(quanto|qual|quais|posso|podemos|da para|da pra|temos|onde)\b')
          .hasMatch(input);
}

double projectedBalance(Iterable<Entry> entries) =>
    entries.where((entry) => entry.countsInPlanned).fold(0.0,
        (sum, entry) => sum + (entry.isIncome ? entry.amount : -entry.amount));

String? answerHouseQuestion({
  required String question,
  required String houseId,
  required DateTime month,
  required Iterable<Entry> entries,
  required Iterable<EntryGroup> groups,
  DateTime? today,
}) {
  final input = normalizeCardOwner(
      replaceSpokenMoney(question, normalize: normalizeCardOwner));
  final source = entries.where((entry) =>
      entry.houseId == houseId &&
      entry.competenceMonth.year == month.year &&
      entry.competenceMonth.month == month.month &&
      entry.countsInPlanned);
  final balance = projectedBalance(source);
  final now = today ?? DateTime.now();
  final day = DateTime(now.year, now.month, now.day);
  final currentExpenses = source.where((entry) => entry.isExpense);
  final upcoming = currentExpenses.where((entry) =>
      !entry.isPaid && entry.dueDate != null && !entry.dueDate!.isBefore(day));
  if (RegExp(r'\b(?:simul\w*|gastar|comprar)\b').hasMatch(input)) {
    final totalPlan = RegExp(
            r'\b(?:r\$\s*)?(\d+(?:[.,]\d+)*)\s+em\s+(\d{1,2})\s*(?:x|parcelas?)\b')
        .firstMatch(input);
    if (totalPlan != null) {
      final total = tryParseMoney(totalPlan[1]!);
      final count = int.parse(totalPlan[2]!);
      if (total == null || total <= 0 || count < 2 || count > 60) return null;
      final first = ((total * 100).round() / count).ceil() / 100;
      return '${money(balance - first)} de saldo previsto no primeiro mês. '
          '${money(total)} em $count parcelas, começando por ${money(first)}. Confira os meses seguintes.';
    }
    final spend =
        RegExp(r'\b(?:gastar|comprar|simular)\s+(?:r\$\s*)?(\d+(?:[.,]\d+)*)')
            .firstMatch(input);
    final listedInstallments = RegExp(r'\b\d{1,2}\s*x\s+de\b').hasMatch(input);
    if (spend != null && !listedInstallments) {
      final amount = tryParseMoney(spend[1]!);
      if (amount == null || amount <= 0) return null;
      final remaining = balance - amount;
      final verdict =
          remaining >= 0 ? 'Cabe no previsto.' : 'Não cabe no previsto.';
      return '${money(remaining)} de saldo previsto após gastar ${money(amount)}. '
          '$verdict ${upcoming.length} conta(s) ainda a vencer neste mês.';
    }
  }
  final installment =
      RegExp(r'\b(\d{1,2})\s*x\s+de\s+(?:r\$\s*)?(\d+(?:[.,]\d+)*)')
          .firstMatch(input);
  if (installment != null) {
    final count = int.parse(installment[1]!);
    final amount = tryParseMoney(installment[2]!);
    if (amount == null || amount <= 0 || count < 2 || count > 60) return null;
    return '${money(balance - amount)} de saldo previsto com uma parcela neste mês. '
        'São $count parcelas de ${money(amount)}, total de ${money(amount * count)}. '
        'Confira os próximos meses antes de decidir.';
  }
  double sum(Iterable<Entry> rows) =>
      rows.fold(0.0, (total, row) => total + row.amount);
  final paid = sum(currentExpenses.where((entry) => entry.isPaid));
  if (input.contains('realizado') || input.contains('previsto x')) {
    final received =
        sum(source.where((entry) => entry.isIncome && entry.isPaid));
    return '${money(balance)} previstos · ${money(received - paid)} realizados. '
        'O realizado considera receitas recebidas e despesas pagas.';
  }
  if (RegExp(r'\b(?:ja (?:foi )?pag[oa]\w*|ja pagamos|ja paguei)\b')
      .hasMatch(input)) {
    return '${money(paid)} em despesas pagas.';
  }
  if (RegExp(r'\b(?:falta pagar|a pagar|em aberto|pendentes?)\b')
      .hasMatch(input)) {
    final pending = currentExpenses.where((entry) => !entry.isPaid);
    final partial = pending.any((entry) => entry.status == 'partial');
    return '${money(sum(pending))} em ${pending.length} despesa(s) em aberto.'
        '${partial ? ' O total inclui o valor integral dos itens pagos parcialmente.' : ''}';
  }
  if (RegExp(r'\b(?:vence|vencer|vencem|vencimentos)\b').hasMatch(input)) {
    final end = input.contains('hoje')
        ? DateTime(day.year, day.month, day.day + 1)
        : input.contains('semana')
            ? DateTime(day.year, day.month,
                day.day + DateTime.daysPerWeek - day.weekday + 1)
            : null;
    final dated = end == null
        ? upcoming
        : entries.where((entry) =>
            entry.houseId == houseId &&
            entry.isExpense &&
            !entry.isPaid &&
            entry.countsInPlanned &&
            entry.dueDate != null &&
            !entry.dueDate!.isBefore(day) &&
            entry.dueDate!.isBefore(end));
    final ordered = dated.toList()
      ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
    return '${money(sum(ordered))} a vencer em ${ordered.length} despesa(s).'
        '${ordered.take(3).map((e) => '\n${dateLabel(e.dueDate)} · ${e.title} · ${money(e.amount)}').join()}';
  }
  if (input.contains('mes anterior') || input.contains('mes passado')) {
    final previous = DateTime(month.year, month.month - 1);
    final last = entries.where((entry) =>
        entry.houseId == houseId &&
        monthStart(entry.competenceMonth) == previous &&
        entry.isExpense &&
        entry.countsInPlanned);
    return '${money(sum(currentExpenses))} em despesas previstas neste mês e ${money(sum(last))} em ${monthLabel(previous)}.';
  }
  if (input.contains('maiores gastos')) {
    final top = currentExpenses.toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));
    if (top.isEmpty) return 'Nenhuma despesa prevista para este mês.';
    final total = sum(top);
    return top
        .take(3)
        .map((entry) => '${money(entry.amount)} · ${entry.title}'
            '${total > 0 ? ' · ${(entry.amount * 100 / total).round()}%' : ''}')
        .join('\n');
  }
  if (input.contains('para onde foi') ||
      input.contains('gastos por categoria')) {
    final names = {
      for (final group in groups.where((group) => group.houseId == houseId))
        group.id: group.name
    };
    final totals = <String, double>{};
    for (final entry in currentExpenses) {
      final label = names[entry.groupId] ?? 'Sem categoria';
      totals.update(label, (total) => total + entry.amount,
          ifAbsent: () => entry.amount);
    }
    final ranked = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return ranked.isEmpty
        ? 'Nenhuma despesa prevista para este mês.'
        : ranked
            .take(3)
            .map((row) => '${money(row.value)} · ${row.key}')
            .join('\n');
  }
  if (input.contains('quanto') &&
      input.contains('hoje') &&
      input.contains('gastar')) {
    final received =
        sum(source.where((entry) => entry.isIncome && entry.isPaid));
    final available = received - sum(currentExpenses);
    return '${money(available > 0 ? available : 0)} de margem nos registros após reservar as despesas previstas. '
        'Considerei apenas receitas recebidas; confira seu saldo bancário.';
  }
  if (RegExp(r'\b(sobra|sobrar|saldo)\b').hasMatch(input)) {
    return '${money(balance)} de saldo previsto, se as receitas entrarem e todas as despesas previstas forem pagas.';
  }
  final category =
      RegExp(r'\b(?:gastamos|gastei|gasto)\s+(?:de|em|com|no|na)\s+(.+?)'
              r'(?:\s+(?:esse|este|nesse|neste)\s+mes)?[?!.]*$')
          .firstMatch(input)?[1]
          ?.trim();
  if (category == null) return null;
  final ids = groups
      .where((group) =>
          group.houseId == houseId &&
          group.kind == 'expense' &&
          normalizeCardOwner(group.name) == category)
      .map((group) => group.id)
      .toSet();
  if (ids.isEmpty)
    return 'Não encontrei essa categoria em ${monthLabel(month)}. Use o nome da categoria como aparece em Mês.';
  final total = source
      .where((entry) => entry.isExpense && ids.contains(entry.groupId))
      .fold(0.0, (sum, entry) => sum + entry.amount);
  return 'Em ${monthLabel(month)}, há ${money(total)} em lançamentos de $category, incluindo os pendentes.';
}

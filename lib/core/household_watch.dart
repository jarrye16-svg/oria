import '../models/entry.dart';
import 'formatters.dart';
import 'quick_entry.dart';

class HouseholdWatch {
  final List<Entry> subscriptions;
  final List<Entry> installments;
  final List<Entry> recurringBills;
  final List<Entry> unusual;
  final Map<String, double> categoriesAbovePattern;

  const HouseholdWatch(this.subscriptions, this.installments, this.unusual,
      this.categoriesAbovePattern,
      {this.recurringBills = const []});

  double get subscriptionTotal =>
      subscriptions.fold(0.0, (sum, entry) => sum + entry.amount);

  factory HouseholdWatch.fromEntries(
      String house, DateTime month, Iterable<Entry> entries) {
    final expenses = entries
        .where((entry) =>
            entry.houseId == house && entry.isExpense && entry.countsInPlanned)
        .toList();
    final current = expenses.where(
        (entry) => monthStart(entry.competenceMonth) == monthStart(month));
    final past = expenses
        .where((entry) => entry.competenceMonth.isBefore(monthStart(month)));
    final subscriptions = <Entry>[],
        installments = <Entry>[],
        unusual = <Entry>[];
    final recurringBills = <Entry>[];
    final subscription = RegExp(
        r'\b(?:assinatura|streaming|aplicativo|app|plano|netflix|spotify|disney|prime video|youtube premium)\b');
    final utility = RegExp(
        r'\b(?:luz|energia|agua|esgoto|internet|banda larga|gas|aluguel|condominio)\b');
    final totals = <String, double>{};
    final historicalTotals = <String, Map<DateTime, double>>{};
    String fingerprint(String title) => normalizeCardOwner(title)
        .replaceFirst(RegExp(r'\s*\(\d+\s*/\s*\d+\)\s*$'), '');
    for (final entry in past) {
      final group = entry.groupId;
      if (group == null) continue;
      final history = historicalTotals.putIfAbsent(group, () => {});
      final period = monthStart(entry.competenceMonth);
      history.update(period, (amount) => amount + entry.amount,
          ifAbsent: () => entry.amount);
    }
    for (final entry in current) {
      final group = entry.groupId;
      if (group != null)
        totals.update(group, (amount) => amount + entry.amount,
            ifAbsent: () => entry.amount);
      final key = fingerprint(entry.title);
      if (entry.installmentSeriesId != null ||
          key != normalizeCardOwner(entry.title)) {
        installments.add(entry);
        continue;
      }
      final same = past.where((previous) =>
          fingerprint(previous.title) == key &&
          previous.cardId == entry.cardId &&
          previous.groupId == entry.groupId);
      final repeats = same.where((previous) =>
          (previous.amount - entry.amount).abs() <= entry.amount * .1);
      if (entry.isRecurring ||
          repeats
                  .map((previous) => monthStart(previous.competenceMonth))
                  .toSet()
                  .length >=
              2) {
        if (subscription.hasMatch(key) && !utility.hasMatch(key)) {
          subscriptions.add(entry);
        } else {
          recurringBills.add(entry);
        }
      }
      if (same.length >= 2) {
        final baseline =
            same.fold(0.0, (sum, previous) => sum + previous.amount) /
                same.length;
        if (entry.amount >= baseline * 1.5 && entry.amount - baseline >= 20)
          unusual.add(entry);
      }
    }
    final above = <String, double>{};
    for (final total in totals.entries) {
      final history = historicalTotals[total.key]?.values;
      if (history == null || history.length < 2) continue;
      final baseline = history.reduce((a, b) => a + b) / history.length;
      if (total.value >= baseline * 1.25 && total.value - baseline >= 20) {
        above[total.key] = baseline;
      }
    }
    return HouseholdWatch(subscriptions, installments, unusual, above,
        recurringBills: recurringBills);
  }
}

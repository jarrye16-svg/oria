import 'package:intl/intl.dart';

import 'entry.dart';
import 'oria_card.dart';

/// A partial entry has no recorded paid amount. Only fully paid items
/// contribute to the confirmed total.
class InvoiceOverview {
  final int totalCents, paidCents, count, paidCount;
  final bool partial, multipleDates;
  final DateTime? due, closing;

  const InvoiceOverview._(this.totalCents, this.paidCents, this.count,
      this.paidCount, this.partial, this.multipleDates, this.due, this.closing);

  factory InvoiceOverview(
      OriaCardModel card, DateTime month, Iterable<Entry> entries) {
    var total = 0, paid = 0, count = 0, paidCount = 0;
    var partial = false;
    final dates = <DateTime>{};
    final defaultDue = _day(month, card.dueDay);
    for (final e in entries) {
      if (e.houseId != card.houseId ||
          e.cardId != card.id ||
          e.competenceMonth.year != month.year ||
          e.competenceMonth.month != month.month ||
          !e.countsInPlanned) continue;
      count++;
      final amount = (e.amount * 100).round();
      total += amount;
      if (e.isPaid) {
        paidCount++;
        paid += amount;
      }
      if (e.status == 'partial') partial = true;
      final date = e.dueDate ?? defaultDue;
      if (date != null) dates.add(DateTime(date.year, date.month, date.day));
    }
    final due =
        dates.isEmpty ? defaultDue : (dates.length == 1 ? dates.first : null);
    final anchor = due ?? month;
    var closing = _day(anchor, card.closingDay);
    if (due != null && closing != null && closing.isAfter(due)) {
      closing = _day(DateTime(anchor.year, anchor.month - 1), card.closingDay);
    }
    return InvoiceOverview._(total, paid, count, paidCount, partial,
        dates.length > 1, due, dates.length > 1 ? null : closing);
  }

  static DateTime? _day(DateTime month, int? day) {
    if (day == null || day < 1 || day > 31) return null;
    final last = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(month.year, month.month, day > last ? last : day);
  }

  bool get settled => count > 0 && count == paidCount;
  int? get remaining => partial || count == 0 ? null : totalCents - paidCents;

  String _format(DateTime d) =>
      DateFormat("d 'de' MMM 'de' y", 'pt_BR').format(d);
  String get dueLabel => multipleDates
      ? 'Vencimentos diferentes'
      : due == null
          ? 'Sem vencimento'
          : 'Vence em ${_format(due!)}';
  String? get closingLabel =>
      closing == null ? null : 'Fecha em ${_format(closing!)}';
}

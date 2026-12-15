import 'oria_card.dart';

class CardBillingCycle {
  final DateTime closing;
  final DateTime due;

  const CardBillingCycle._(this.closing, this.due);

  DateTime get month => DateTime(due.year, due.month);

  /// On the closing day the next cycle starts. Invoice month is the month
  /// of its due date, which can differ from the month of its closing.
  static CardBillingCycle? forPurchase(OriaCardModel card, DateTime purchase) {
    final closingDay = card.closingDay;
    final dueDay = card.dueDay;
    if (closingDay == null ||
        closingDay < 1 ||
        closingDay > 31 ||
        dueDay == null ||
        dueDay < 1 ||
        dueDay > 31) return null;

    final day = DateTime(purchase.year, purchase.month, purchase.day);
    var closing = _inMonth(day.year, day.month, closingDay);
    if (!day.isBefore(closing)) {
      closing = _inMonth(day.year, day.month + 1, closingDay);
    }
    final dueMonth = closing.month + (dueDay < closingDay ? 1 : 0);
    return CardBillingCycle._(
      closing,
      _inMonth(closing.year, dueMonth, dueDay),
    );
  }

  static DateTime _inMonth(int year, int month, int day) {
    final last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day > last ? last : day);
  }
}

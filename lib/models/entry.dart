class Entry {
  final String id;
  final String houseId;
  final String? groupId;
  final String title;
  final double amount;
  final String type;
  final String status;
  final DateTime competenceMonth;
  final DateTime? dueDate;
  final String? responsible;
  final String? notes;
  final bool isRecurring;
  final DateTime? paidAt;
  final String? mode;
  final String? cardId;
  final String? goalId;
  final String? installmentSeriesId;
  final DateTime? updatedAt;

  const Entry({
    required this.id,
    required this.houseId,
    required this.groupId,
    required this.title,
    required this.amount,
    required this.type,
    required this.status,
    required this.competenceMonth,
    required this.dueDate,
    required this.responsible,
    required this.notes,
    required this.isRecurring,
    required this.paidAt,
    required this.mode,
    required this.cardId,
    required this.goalId,
    this.installmentSeriesId,
    this.updatedAt,
  });

  factory Entry.fromMap(Map<String, dynamic> map) {
    return Entry(
      id: map['id'] as String,
      houseId: map['house_id'] as String,
      groupId: map['group_id'] as String?,
      title: map['title'] as String,
      amount: (map['amount'] as num).toDouble(),
      type: map['type'] as String,
      status: map['status'] as String,
      competenceMonth: DateTime.parse(map['competence_month'] as String),
      dueDate: map['due_date'] == null
          ? null
          : DateTime.parse(map['due_date'] as String),
      responsible: map['responsible'] as String?,
      notes: map['notes'] as String?,
      isRecurring: map['is_recurring'] as bool? ?? false,
      paidAt: map['paid_at'] == null
          ? null
          : DateTime.parse(map['paid_at'] as String),
      mode: map['mode'] as String?,
      cardId: map['card_id'] as String?,
      goalId: map['goal_id'] as String?,
      installmentSeriesId: map['installment_series_id'] as String?,
      updatedAt: DateTime.tryParse('${map['updated_at'] ?? ''}'),
    );
  }

  bool get canReclassify =>
      cardId == null &&
      goalId == null &&
      installmentSeriesId == null &&
      !isRecurring;

  bool get isIncome =>
      type == 'income' ||
      (mode == 'income' && cardId == null && goalId == null);
  bool get isExpense => !isIncome && type == 'expense';
  bool get isPaid => status == 'paid';
  bool get countsInPlanned => status != 'ignored' && status != 'canceled';
  bool get countsInReal => status == 'paid' || status == 'partial';
}

import '../models/entry.dart';

/// Filtros e busca da tela Mês (antes não havia nenhum).
enum EntryTypeFilter { all, income, expense }

enum EntryStatusFilter { all, paid, pending }

enum EntrySort { date, amountDesc, title }

class EntryFilter {
  final String query;
  final EntryTypeFilter type;
  final EntryStatusFilter status;
  final EntrySort sort;

  /// Categoria (grupo) escolhida; nula mostra todas.
  final String? groupId;

  const EntryFilter({
    this.groupId,
    this.query = '',
    this.type = EntryTypeFilter.all,
    this.status = EntryStatusFilter.all,
    this.sort = EntrySort.date,
  });

  bool get isActive =>
      query.trim().isNotEmpty ||
      type != EntryTypeFilter.all ||
      status != EntryStatusFilter.all ||
      groupId != null;

  EntryFilter copyWith({
    String? query,
    EntryTypeFilter? type,
    EntryStatusFilter? status,
    EntrySort? sort,
    String? groupId,
    bool clearGroup = false,
  }) {
    return EntryFilter(
      groupId: clearGroup ? null : (groupId ?? this.groupId),
      query: query ?? this.query,
      type: type ?? this.type,
      status: status ?? this.status,
      sort: sort ?? this.sort,
    );
  }

  bool matches(Entry entry) {
    if (type == EntryTypeFilter.income && !entry.isIncome) return false;
    if (type == EntryTypeFilter.expense && !entry.isExpense) return false;
    if (status == EntryStatusFilter.paid && !entry.isPaid) return false;
    if (status == EntryStatusFilter.pending && entry.isPaid) return false;
    if (groupId != null && entry.groupId != groupId) return false;
    return matchesQuery(entry, query);
  }

  /// Aplica filtros e ordem sem alterar a lista original.
  List<Entry> apply(Iterable<Entry> entries) {
    final result = entries.where(matches).toList();
    switch (sort) {
      case EntrySort.date:
        result.sort((a, b) {
          final da = a.dueDate ?? a.competenceMonth;
          final db = b.dueDate ?? b.competenceMonth;
          final byDate = da.compareTo(db);
          return byDate != 0 ? byDate : _compareTitle(a, b);
        });
      case EntrySort.amountDesc:
        result.sort((a, b) {
          final byAmount = b.amount.compareTo(a.amount);
          return byAmount != 0 ? byAmount : _compareTitle(a, b);
        });
      case EntrySort.title:
        result.sort(_compareTitle);
    }
    return result;
  }
}

int _compareTitle(Entry a, Entry b) =>
    foldText(a.title).compareTo(foldText(b.title));

/// Busca por nome, observação ou valor ("150", "150,00", "1.234,56",
/// "R$ 50"), sem diferenciar maiúsculas nem acentos.
bool matchesQuery(Entry entry, String rawQuery) {
  final query = foldText(rawQuery).trim();
  if (query.isEmpty) return true;
  if (foldText(entry.title).contains(query)) return true;
  if (foldText(entry.notes ?? '').contains(query)) return true;

  final amountQuery = query.replaceAll('r\$', '').replaceAll(' ', '');
  if (amountQuery.isEmpty || !RegExp(r'^[0-9.,]+$').hasMatch(amountQuery)) {
    return false;
  }
  return amountSearchTexts(entry.amount).any((t) => t.contains(amountQuery));
}

/// Formas escritas de um valor: 1.234,56 / 1234,56 / 1234.56.
List<String> amountSearchTexts(double amount) {
  final cents = (amount * 100).round();
  final whole = (cents ~/ 100).toString();
  final fraction = (cents % 100).toString().padLeft(2, '0');
  final grouped = whole.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  return ['$grouped,$fraction', '$whole,$fraction', '$whole.$fraction'];
}

const _accents = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a',
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
  'ç': 'c', 'ñ': 'n',
};

String foldText(String text) {
  final lower = text.toLowerCase();
  final buffer = StringBuffer();
  for (final char in lower.split('')) {
    buffer.write(_accents[char] ?? char);
  }
  return buffer.toString();
}

import 'money_parser.dart';

enum QuickPayment { credit, immediate, unspecified }

class QuickEntry {
  final String title;
  final double amount;
  final QuickPayment payment;

  const QuickEntry(this.title, this.amount, this.payment);

  static final _credit = RegExp(
      r'\b(?:(?:no\s+)?cart[aã]o(?:\s+de)?\s+)?cr[eé]dito\b',
      caseSensitive: false);
  static final _immediate =
      RegExp(r'\b(?:pix|d[eé]bito|dinheiro)\b', caseSensitive: false);
  static final _amount =
      RegExp(r'(?:R\$\s*)?-?\d+(?:[.,]\s*\d+)*', caseSensitive: false);

  static QuickEntry? parse(String transcript) {
    // Accept common numeric transcripts; leave ambiguous amounts for review.
    final phrase = transcript.replaceAllMapped(
      RegExp(
          r'(\d+)\s+(reais?\s+e\s+|v[ií]rgula\s+)(\d{1,2})(?:\s+centavos?)?\b',
          caseSensitive: false),
      (m) =>
          '${m[1]},${m[2]!.toLowerCase().startsWith('r') ? m[3]!.padLeft(2, '0') : m[3]}',
    );
    final matches = _amount.allMatches(phrase).toList();
    if (matches.length != 1) return null;
    final match = matches.single;
    if (RegExp(r'^\s*centavos?\b', caseSensitive: false)
        .hasMatch(phrase.substring(match.end))) return null;
    final amount =
        tryParseMoney(match[0]!.replaceAll(RegExp(r'\s+'), '').toUpperCase());
    if (amount == null || amount <= 0 || amount > 9999999999.99) return null;
    var description =
        '${phrase.substring(0, match.start)} ${phrase.substring(match.end)}';
    final credit = _credit.hasMatch(description);
    final immediate = _immediate.hasMatch(description);
    if (credit && immediate) return null;
    description = description
        .replaceAll(_credit, ' ')
        .replaceAll(_immediate, ' ')
        .replaceAll(
            RegExp(r'\b(?:reais?|centavos?)\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s,.;:]+|[\s,.;:]+$'), '')
        .replaceFirst(
            RegExp(r'^(?:comprei|gastei|paguei)\b\s*', caseSensitive: false),
            '')
        .replaceFirst(
            RegExp(r'^(?:no|na|em|de|com)\s+', caseSensitive: false), '');
    if (description.isNotEmpty) {
      description =
          '${description[0].toUpperCase()}${description.substring(1)}';
    }
    return QuickEntry(
        description,
        amount,
        credit
            ? QuickPayment.credit
            : immediate
                ? QuickPayment.immediate
                : QuickPayment.unspecified);
  }
}

String normalizeCardOwner(String value) => value
    .toLowerCase()
    .trim()
    .replaceAll(RegExp('[áàâãä]'), 'a')
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[íìîï]'), 'i')
    .replaceAll(RegExp('[óòôõö]'), 'o')
    .replaceAll(RegExp('[úùûü]'), 'u')
    .replaceAll('ç', 'c')
    .replaceAll(RegExp(r'\s+'), ' ');

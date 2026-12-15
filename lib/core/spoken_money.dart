const _small = {
  'zero': 0,
  'um': 1,
  'uma': 1,
  'dois': 2,
  'duas': 2,
  'tres': 3,
  'quatro': 4,
  'cinco': 5,
  'seis': 6,
  'sete': 7,
  'oito': 8,
  'nove': 9,
  'dez': 10,
  'onze': 11,
  'doze': 12,
  'treze': 13,
  'catorze': 14,
  'quatorze': 14,
  'quinze': 15,
  'dezesseis': 16,
  'dezessete': 17,
  'dezoito': 18,
  'dezenove': 19,
  'vinte': 20,
  'trinta': 30,
  'quarenta': 40,
  'cinquenta': 50,
  'sessenta': 60,
  'setenta': 70,
  'oitenta': 80,
  'noventa': 90,
  'cem': 100,
  'cento': 100,
  'duzentos': 200,
  'trezentos': 300,
  'quatrocentos': 400,
  'quinhentos': 500,
  'seiscentos': 600,
  'setecentos': 700,
  'oitocentos': 800,
  'novecentos': 900,
};

final _words = _small.keys.join('|');
final _numberWords = '(?:(?:$_words|mil)(?:\\s+(?:e\\s+)?)?)+';
final _currency = RegExp(
  '\\b($_numberWords)\\s+rea(?:l|is)\\b(?:\\s+e\\s+($_numberWords|[0-9]{1,2})\\s+centavos?\\b)?',
  caseSensitive: false,
);
final _cents =
    RegExp('\\b($_numberWords)\\s+centavos?\\b', caseSensitive: false);

String replaceSpokenMoney(
  String phrase, {
  required String Function(String) normalize,
}) {
  final normalized = normalize(phrase);
  // The caller supplies a normalized string with the same indices.
  final matches = [..._currency.allMatches(normalized)];
  for (final match in _cents.allMatches(normalized)) {
    if (!matches.any(
        (amount) => match.start >= amount.start && match.end <= amount.end)) {
      matches.add(match);
    }
  }
  matches.sort((a, b) => b.start.compareTo(a.start));
  for (final match in matches) {
    final isReais = match.groupCount == 2;
    final whole = _parseWords(match[1]!);
    final fraction = isReais ? _parseWords(match[2] ?? 'zero') : whole;
    if (whole == null || fraction == null || fraction > 99) continue;
    final integer = isReais ? whole : 0;
    phrase = phrase.replaceRange(
      match.start,
      match.end,
      'R\$ $integer,${fraction.toString().padLeft(2, '0')}',
    );
  }
  return phrase;
}

int? _parseWords(String input) {
  final value = input.trim();
  final numeric = int.tryParse(value);
  if (numeric != null) return numeric;
  final halves = value.split(RegExp(r'\bmil\b'));
  if (halves.length > 2) return null;
  int? parseGroup(String text) {
    final terms = text
        .trim()
        .replaceFirst(RegExp(r'^e\s+'), '')
        .split(RegExp(r'\s+e\s+'));
    var previousRank = 3;
    var sum = 0;
    for (final term in terms) {
      final number = _small[term];
      if (number == null) return null;
      final rank = number >= 100
          ? 2
          : number >= 20
              ? 1
              : 0;
      if (rank >= previousRank || (term == 'cem' && terms.length > 1))
        return null;
      previousRank = rank;
      sum += number;
    }
    return sum;
  }

  if (halves.length == 1) return parseGroup(value);
  final thousands = halves.first.trim().isEmpty ? 1 : parseGroup(halves.first);
  final rest = halves.last.trim().isEmpty ? 0 : parseGroup(halves.last);
  return thousands == null || rest == null ? null : thousands * 1000 + rest;
}

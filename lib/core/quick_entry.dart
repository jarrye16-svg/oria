import 'money_parser.dart';
import 'spoken_money.dart';
import '../models/oria_card.dart';
import '../models/entry_group.dart';

enum QuickPayment { credit, immediate, unspecified }

class QuickEntry {
  final String title;
  final double amount;
  final QuickPayment payment;
  final int purchaseDayOffset;
  final Set<String> matchingCardIds;
  final String? category;
  final bool unnamedCatalogCard;
  final bool isIncome;
  final int? dueDay;
  final int? installmentCount;
  final bool perInstallment;
  final bool splitEqually;
  final bool hasPurchaseDate;
  final bool needsReview;
  final bool dueToday;
  final bool recurring;

  const QuickEntry(this.title, this.amount, this.payment,
      {this.purchaseDayOffset = 0,
      this.matchingCardIds = const {},
      this.category,
      this.unnamedCatalogCard = false,
      this.isIncome = false,
      this.dueDay,
      this.installmentCount,
      this.perInstallment = false,
      this.splitEqually = false,
      this.hasPurchaseDate = false,
      this.needsReview = false,
      this.dueToday = false,
      this.recurring = false});

  DateTime? dueDate(DateTime month) {
    final day = dueDay;
    if (day == null) return null;
    final last = DateTime(month.year, month.month + 1, 0).day;
    return day <= last ? DateTime(month.year, month.month, day) : null;
  }

  QuickEntry guided({
    QuickPayment? payment,
    String? cardId,
    bool? recurring,
    bool? splitEqually,
    String? title,
    double? amount,
    bool? isIncome,
  }) =>
      QuickEntry(
          title ?? this.title, amount ?? this.amount, payment ?? this.payment,
          purchaseDayOffset: purchaseDayOffset,
          matchingCardIds: cardId != null
              ? {cardId}
              : payment == null
                  ? matchingCardIds
                  : const {},
          category: category,
          unnamedCatalogCard:
              (payment ?? this.payment) == QuickPayment.credit &&
                  cardId == null,
          isIncome: isIncome ?? this.isIncome,
          dueDay: dueDay,
          installmentCount: installmentCount,
          perInstallment: perInstallment,
          splitEqually: splitEqually ?? this.splitEqually,
          hasPurchaseDate: hasPurchaseDate,
          needsReview: needsReview,
          dueToday: dueToday,
          recurring: recurring ?? this.recurring);

  static final _credit = RegExp(
      r'\b(?:(?:(?:no|pelo|com o)\s+)?(?:(?:meu|nosso)\s+)?cart[aã]o(?:\s+de)?\s+)?cr[eé]dito\b',
      caseSensitive: false);
  static final _immediate =
      RegExp(r'\b(?:pix|d[eé]bito|dinheiro)\b', caseSensitive: false);
  static final _paymentLead = RegExp(
    r'(?:\be\s+)?(?:paguei\s+)?(?:pelo|por|via|no|na|em|com)\s*$',
    caseSensitive: false,
  );
  static final _amount =
      RegExp(r'(?:R\$\s*)?-?\d+(?:[.,]\s*\d+)*', caseSensitive: false);

  static bool describesInvoicePayment(String phrase) => RegExp(
          r'\b(?:pag\w*|quit\w*|liquid\w*)\b.{0,45}\bfatura\b|\bfatura\b.{0,35}\b(?:paga|quitada|liquidada)\b')
      .hasMatch(normalizeCardOwner(phrase));

  static QuickEntry? parse(String transcript,
      {Iterable<OriaCardModel> cards = const []}) {
    if (transcript.length > 180 || describesInvoicePayment(transcript))
      return null;
    // Accept common numeric transcripts; leave ambiguous amounts for review.
    final compact = transcript.trim().replaceAll(RegExp(r'\s+'), ' ');
    final normalized = normalizeCardOwner(compact);
    final income = RegExp(
            r'^(?:recebi|ganhei|recebemos|entrada de|entrou|vendi|salario|gorjeta)\b')
        .hasMatch(normalized);
    final hasPurchaseDate =
        RegExp(r'\b(?:hoje|ontem|amanha)\b').hasMatch(normalized);
    final duePattern = RegExp(
        r'\b(?:(?:vence|vencimento(?:\s+no)?)\s+(?:dia\s+)?|dia\s+)(\d{1,2})\b');
    final installmentsPattern = RegExp(
        r'\b(?:em\s+)?(\d{1,2})\s*(?:x\b|parcelas?\b|vezes\b)(\s+de\b)?');
    final recurring = RegExp(
        r'\b(?:todo mes|todos os meses|mensalmente|mensal|recorrente)\b');
    final splitPattern = RegExp(
        r'\b(?:metade(?: (?:de|para) cada um(?:a)?)?|dividid[oa]s?(?: com a casa)?|meio a meio|50\s*/\s*50|dividi(?:r)? (?:em dois|com a casa))\b');
    final dueMatch = duePattern.firstMatch(normalized);
    final installments = installmentsPattern.firstMatch(normalized);
    final dueDay = int.tryParse(dueMatch?[1] ?? '');
    final count = int.tryParse(installments?[1] ?? '');
    final split = splitPattern.hasMatch(normalized) ||
        RegExp(r'^rachar\b').hasMatch(normalized);
    final spans = [
      ...duePattern.allMatches(normalized),
      ...installmentsPattern.allMatches(normalized),
      ...splitPattern.allMatches(normalized),
      ...recurring.allMatches(normalized),
    ]..sort((a, b) => b.start.compareTo(a.start));
    var statement = compact;
    for (final span in spans) {
      statement = statement.replaceRange(span.start, span.end, ' ');
    }
    final spoken = replaceSpokenMoney(statement, normalize: normalizeCardOwner);
    final phrase = spoken.replaceAllMapped(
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
        '${phrase.substring(0, match.start)} ${phrase.substring(match.end)}'
            .trim()
            .replaceAll(RegExp(r'\s+'), ' ');
    final named = _matchCard(description, cards);
    if (named != null) {
      description = description.replaceRange(named.start, named.end, ' ');
    }
    final unnamedCatalogCard = named == null &&
        RegExp(r'\bcartao\s+(?:(?:de\s+)?credito\s+)?(?:do|da)\s+[a-z]')
            .hasMatch(normalizeCardOwner(description));
    final credit = named != null ||
        unnamedCatalogCard ||
        _credit.hasMatch(description) ||
        RegExp(r'\b(?:no|pelo|com o)\s+cart[aã]o\b', caseSensitive: false)
            .hasMatch(description);
    final immediate = _immediate.hasMatch(description) ||
        RegExp(r'^paguei\b', caseSensitive: false).hasMatch(description) &&
            !credit;
    if ((credit && immediate) || (income && credit)) return null;
    final purchaseDayOffset = RegExp(r'\bontem\b', caseSensitive: false)
            .hasMatch(description)
        ? -1
        : RegExp(r'\bamanh[aã]\b', caseSensitive: false).hasMatch(description)
            ? 1
            : 0;
    description = description.replaceAllMapped(
      credit
          ? RegExp(
              r'\b(?:(?:no|pelo|com o)\s+)?(?:(?:meu|nosso)\s+)?cart[aã]o(?:\s+de\s+cr[eé]dito)?\b|\bcr[eé]dito\b',
              caseSensitive: false)
          : _immediate,
      (payment) => ' ',
    );
    if (credit || immediate)
      description = description.trim().replaceFirst(_paymentLead, '');
    description = description
        .replaceAll(
            RegExp(r'\b(?:hoje|ontem|amanh[aã]|caiu)\b', caseSensitive: false),
            ' ')
        .replaceAll(
            RegExp(r'\b(?:reais?|centavos?)\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s,.;:]+|[\s,.;:]+$'), '')
        .replaceFirst(
            RegExp(
                r'^(?:comprei|gastei|paguei|recebi|recebemos|ganhei|entrada de|entrou|vendi|parcelei|rachar)\b\s*',
                caseSensitive: false),
            '')
        .replaceFirst(
            RegExp(r'^(?:(?:no|na|em|de|do|da|com|o|a|um|uma)\s+)+',
                caseSensitive: false),
            '')
        .replaceFirst(
            RegExp(r'\s+(?:no|na|de|do|da|por|via)$', caseSensitive: false), '')
        .trim();
    if (description.isNotEmpty) {
      description =
          '${description[0].toUpperCase()}${description.substring(1)}';
    }
    if (const {'no', 'na', 'em', 'de', 'do', 'da', 'com'}
        .contains(normalizeCardOwner(description))) description = '';
    if (description.isEmpty && income) {
      description =
          RegExp(r'\bpix\b').hasMatch(normalized) ? 'Pix' : 'Recebimento';
    }
    final explicitTag =
        RegExp(r'\b(?:tag|categoria)\s+([^,.;:]+)$', caseSensitive: false)
            .firstMatch(description);
    String? namedTag;
    if (explicitTag != null) {
      final tag = explicitTag[1]!.trim();
      if (tag.isNotEmpty && tag.length <= 48) {
        namedTag = '${tag[0].toUpperCase()}${tag.substring(1)}';
        description = description
            .substring(0, explicitTag.start)
            .replaceFirst(RegExp(r'[\s,;:]+$'), '');
        if (description.isEmpty) description = namedTag;
      }
    }
    final category = income ? null : namedTag ?? suggestCategory(description);
    if (category == 'Combustível' &&
        const {'abasteci', 'eu abasteci'}
            .contains(normalizeCardOwner(description))) {
      description = category!;
    }
    return QuickEntry(
        description,
        amount,
        credit
            ? QuickPayment.credit
            : immediate
                ? QuickPayment.immediate
                : QuickPayment.unspecified,
        purchaseDayOffset: purchaseDayOffset,
        matchingCardIds: named?.ids ?? const {},
        category: category,
        unnamedCatalogCard: unnamedCatalogCard,
        isIncome: income,
        dueDay: dueDay,
        installmentCount:
            count != null && count >= 2 && count <= 60 ? count : null,
        perInstallment: installments?[2] != null,
        splitEqually: split,
        hasPurchaseDate: hasPurchaseDate,
        dueToday: dueDay == null && RegExp(r'\bhoje\b').hasMatch(normalized),
        recurring: recurring.hasMatch(normalized),
        needsReview: (count != null && (count < 2 || count > 60)) ||
            duePattern.allMatches(normalized).length > 1 ||
            installmentsPattern.allMatches(normalized).length > 1);
  }

  static ({int start, int end, Set<String> ids})? _matchCard(
    String description,
    Iterable<OriaCardModel> cards,
  ) {
    final normalized = normalizeCardOwner(description);
    final aliases = <String, Set<String>>{};
    for (final card in cards.where((card) => card.isActive)) {
      final owner = normalizeCardOwner(card.ownerName);
      final name = normalizeCardOwner(card.name);
      final baseName = owner.isNotEmpty && name.endsWith(' $owner')
          ? name
              .substring(0, name.length - owner.length)
              .trim()
              .replaceFirst(RegExp(r'\s*-\s*$'), '')
          : name;
      final bank = normalizeCardOwner(card.bankName);
      final labels = {name, baseName, bank};
      for (final alias in {
        ...labels,
        for (final label in labels)
          if (label.startsWith('banco ')) label.substring(6).trim(),
      }) {
        if (alias.length < 3 ||
            const {'casa', 'cartao', 'credito', 'debito'}.contains(alias))
          continue;
        (aliases[alias] ??= {}).add(card.id);
      }
    }
    final matches = <({int start, int end, Set<String> ids})>[];
    for (final alias in aliases.keys) {
      final pattern = RegExp(
        r'\b(?:(?:no|na|do|da|com|pelo|pela|via)\s+(?:(?:meu|minha|o|a)\s+)?(?:cartao\s+(?:(?:de\s+)?credito\s+)?(?:(?:do|da)\s+)?)?|cartao\s+)'
        '${RegExp.escape(alias)}'
        r'(?![a-z0-9])',
      );
      final match = pattern.firstMatch(normalized);
      if (match != null)
        matches.add((start: match.start, end: match.end, ids: aliases[alias]!));
    }
    if (matches.isEmpty) return null;
    matches.sort((a, b) => (b.end - b.start).compareTo(a.end - a.start));
    final best = matches.first;
    if (matches
        .any((other) => other.end <= best.start || other.start >= best.end))
      return null;
    return best;
  }

  static const _categoryRules = {
    'Combustível':
        r'\b(?:abastec\w*|combustivel|gasolina|etanol|diesel|posto)\b',
    'Energia': r'\b(?:luz|energia eletrica)\b',
    'Mercado': r'\b(?:mercado|supermercado|atacadao|hortifruti)\b',
    'Farmácia': r'\b(?:farmacia|drogaria|remedio|medicamento)\b',
    'Restaurantes':
        r'\b(?:restaurante|almoco|jantar|lanch\w*|ifood|delivery)\b',
    'Transporte': r'\b(?:uber|taxi|pedagio|estacionamento|onibus|metro)\b',
  };

  static String? suggestCategory(String description) {
    final normalized = normalizeCardOwner(description);
    if (normalized == 'abasteci') return 'Combustível';
    final candidates = _categoryRules.entries
        .where((rule) => RegExp(rule.value).hasMatch(normalized))
        .toList();
    return candidates.length == 1 ? candidates.single.key : null;
  }
}

String? matchQuickCategory(
    Iterable<EntryGroup> groups, String kind, String? suggestion) {
  if (suggestion == null) return null;
  final target = normalizeCardOwner(suggestion);
  final candidates = groups.where((group) => group.kind == kind);
  final exact =
      candidates.where((group) => normalizeCardOwner(group.name) == target);
  if (exact.length == 1) return exact.single.id;
  final aliases = switch (suggestion) {
    'Mercado' => ['supermercado', 'supermercados', 'mercados'],
    'Combustível' => ['combustiveis', 'gasolina', 'posto', 'postos'],
    'Farmácia' => ['farmacias', 'drogaria', 'medicamentos'],
    'Restaurantes' => ['restaurante', 'refeicoes'],
    'Transporte' => ['transportes'],
    _ => const <String>[],
  };
  final matching = candidates
      .where((group) => aliases.contains(normalizeCardOwner(group.name)));
  return matching.length == 1 ? matching.single.id : null;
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

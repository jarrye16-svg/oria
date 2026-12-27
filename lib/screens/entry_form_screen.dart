import 'dart:async';

import '../widgets/oria_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/theme.dart';
import '../core/formatters.dart';
import '../core/friendly_error.dart';
import '../core/quick_entry.dart';
import '../core/request_id.dart';
import '../core/status.dart';
import '../models/card_billing_cycle.dart';
import '../models/entry.dart';
import '../models/entry_group.dart';
import '../models/goal.dart';
import '../models/house.dart';
import '../models/oria_card.dart';
import '../services/auth_service.dart';
import '../services/card_service.dart';
import '../services/entry_service.dart';
import '../services/goal_service.dart';
import '../services/member_service.dart';
import '../services/house_assistant_fallback.dart';
import '../models/house_member_info.dart';
import '../widgets/form_error_banner.dart';
import '../widgets/confirm_entry_deletion.dart';

String _entryCardDisplayName(OriaCardModel card) {
  final name = _entryCleanCardName(card.name, card.ownerName);
  if (card.ownerName.trim().isEmpty) return name;
  return '$name - ${card.ownerName.trim()}';
}

String _entryCleanCardName(String name, String ownerName) {
  var cleaned = name.trim();
  final owner = ownerName.trim();

  if (owner.isEmpty) return cleaned;

  final normalizedCleaned = cleaned.toLowerCase();
  final normalizedOwner = owner.toLowerCase();

  if (normalizedCleaned.endsWith(' $normalizedOwner')) {
    cleaned = cleaned.substring(0, cleaned.length - owner.length).trim();
  }

  if (normalizedCleaned.endsWith('- $normalizedOwner')) {
    cleaned = cleaned.substring(0, cleaned.length - owner.length - 1).trim();
  }

  return cleaned.isEmpty ? name.trim() : cleaned;
}

class EntryFormScreen extends StatefulWidget {
  final House house;
  final DateTime month;
  final List<EntryGroup> groups;
  final Entry? entry;
  final String? initialMode;
  final String? initialCardId;
  final String? initialPhrase;
  final QuickEntry? guidedDraft;
  final String? guidedGroupId;
  final DateTime? guidedDueDate;
  final String? guidedResponsible;
  final bool pickDueDateOnOpen;
  final List<Entry> learningEntries;
  final void Function(List<EntryWriteReceipt>)? onVinciSaved;

  const EntryFormScreen({
    super.key,
    required this.house,
    required this.month,
    required this.groups,
    this.entry,
    this.initialMode,
    this.initialCardId,
    this.initialPhrase,
    this.guidedDraft,
    this.guidedGroupId,
    this.guidedDueDate,
    this.guidedResponsible,
    this.pickDueDateOnOpen = false,
    this.learningEntries = const [],
    this.onVinciSaved,
  });

  @override
  State<EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends State<EntryFormScreen> {
  final _auth = AuthService();
  final _service = EntryService();
  final _cardService = CardService();
  final _goalService = GoalService();
  final _formKey = GlobalKey<FormState>();
  final _formScroll = ScrollController();
  bool _submitted = false;
  final _quickPhrase = TextEditingController();
  late final Future<void> _cardsReady;
  bool _readingPhrase = false;
  bool _canAskAssistant = false;
  List<HouseMemberInfo> _members = [];
  String? _responsible;
  bool _splitEqually = false;
  bool _assistantDraft = false;
  DateTime? _assistantMonth;
  int _penniesRemainder = 0;
  int? _draftAmountCents;
  int? _draftInstallments;
  String? _phraseError;

  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _notesController;
  late final TextEditingController _installmentCountController;

  late List<EntryGroup> _groups;
  late String _mode;
  late String _type;
  late String _status;

  String _incomeDestination = 'home';

  String? _groupId;
  String? _cardId;
  String? _goalId;
  DateTime? _dueDate;
  DateTime? _quickPurchaseDate;
  bool _isRecurring = false;
  bool _isInstallmentPlan = false;
  bool _saving = false;
  String? _saveError;
  bool _quickCredit = false;
  bool _quickCategorized = false;
  String? _newSuggestedCategory;
  Set<String> _quickCardMatches = const {};
  bool _quickCardNeedsChoice = false;
  bool _loadingCards = true;
  bool _cardsUnavailable = false;
  int _cardPickerRevision = 0;
  final String _requestId = newRequestId();
  final List<String> _installmentRequestIds = [];

  List<OriaCardModel> _cards = [];
  List<Goal> _goals = [];

  bool get _isIncome => _mode == EntryMode.income;
  bool get _isCard => _mode == EntryMode.cardInvoice;
  bool get _isGoal => _mode == EntryMode.goalContribution;
  bool get _usesTag => _mode == EntryMode.fixedExpense;

  /// Contas e entradas deixam escolher a categoria (antes as entradas iam
  /// sempre para a primeira categoria de entrada, sem opção).
  bool get _choosesCategory =>
      _usesTag || _isIncome || (_isCard && _quickCategorized);
  bool get _incomeToGoal => _isIncome && _incomeDestination == 'goal';

  bool get _modeLocked => widget.initialMode != null || widget.entry != null;

  String get _cardHelp {
    if (_loadingCards) return 'Carregando os cartões da casa…';
    if (_cardsUnavailable) return 'Não consegui carregar os cartões da casa.';
    if (!_quickCredit || _cardId != null) {
      return 'A compra será vinculada à fatura deste cartão.';
    }
    if (_cards.any((card) => card.isActive)) {
      return 'Escolha em qual cartão lançar a compra.';
    }
    return 'Cadastre um cartão ativo na aba Cartões.';
  }

  String get _currentUserLabel {
    final user = _auth.currentUser;
    final email = user?.email?.trim();
    if (email != null && email.isNotEmpty) return email;
    return 'usuário logado';
  }

  @override
  void initState() {
    super.initState();

    final entry = widget.entry;
    _groups = List<EntryGroup>.from(widget.groups);

    _titleController = TextEditingController(text: entry?.title ?? '');
    _amountController = TextEditingController(
      text: entry == null ? '' : formatMoneyInputValue(entry.amount),
    );
    _notesController = TextEditingController(text: entry?.notes ?? '');
    _installmentCountController = TextEditingController(text: '2');

    _mode = entry?.mode ??
        widget.initialMode ??
        (entry?.type == EntryType.income
            ? EntryMode.income
            : EntryMode.fixedExpense);
    _type = entry?.type ?? _typeFromMode(_mode);
    _status = entry?.status ?? _defaultStatusForMode(_mode);
    _groupId = entry?.groupId ?? _defaultGroupId(_type, _mode);
    _cardId = entry?.cardId ?? widget.initialCardId;
    _goalId = entry?.goalId;
    _incomeDestination =
        entry?.goalId != null && _mode == EntryMode.income ? 'goal' : 'home';
    _dueDate = entry?.dueDate;
    _isRecurring = entry?.isRecurring ?? false;

    _responsible = entry?.responsible ?? widget.guidedResponsible;
    _cardsReady = _loadCards();
    _loadGoals();
    if (widget.pickDueDateOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pickDate();
      });
    }
    if (widget.guidedDraft case final draft?) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _cardsReady;
        if (mounted) await _applyQuickDraft(draft);
      });
    } else if (widget.initialPhrase case final phrase?) {
      _quickPhrase.text = phrase;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fillFromPhrase();
      });
    }
  }

  Future<void> _loadCards() async {
    try {
      final cards = await _cardService
          .getCards(widget.house.id)
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;
      setState(() {
        _cards = cards;
        _loadingCards = false;
        if (_quickCredit) {
          if (_cardId == null) _suggestOwnCard();
        } else {
          _cardId ??= cards.isEmpty ? null : cards.first.id;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingCards = false;
        _cardsUnavailable = true;
      });
    }
  }

  Future<void> _loadGoals() async {
    try {
      final goals = await _goalService.getGoals(widget.house.id);
      if (!mounted) return;
      setState(() {
        _goals = goals;
        _goalId ??= goals.isEmpty ? null : goals.first.id;
      });
    } catch (_) {}
  }

  void _suggestOwnCard() {
    if (_quickCardNeedsChoice) return;
    final candidates = _cards.where((card) =>
        card.isActive &&
        (_quickCardMatches.isEmpty || _quickCardMatches.contains(card.id)));
    if (_quickCardMatches.isNotEmpty && candidates.length == 1) {
      _cardId = candidates.single.id;
      _cardPickerRevision++;
      return;
    }
    final name = normalizeCardOwner(
      '${_auth.currentUser?.userMetadata?['full_name'] ?? ''}',
    );
    final own = name.isEmpty || name == 'casa'
        ? <OriaCardModel>[]
        : candidates
            .where((card) => normalizeCardOwner(card.ownerName) == name)
            .toList();
    final eligible = own.isEmpty && _quickCardMatches.isEmpty
        ? candidates
            .where((card) => normalizeCardOwner(card.ownerName) == 'casa')
            .toList()
        : own;
    if (eligible.length == 1) {
      _cardId = eligible.single.id;
      _cardPickerRevision++;
    }
  }

  Future<void> _applyQuickDraft(QuickEntry draft) async {
    if (draft.isIncome) {
      _changeMode(EntryMode.income);
    } else if (draft.payment != QuickPayment.unspecified) {
      _setQuickPayment(draft.payment, draft);
    } else {
      _changeMode(EntryMode.fixedExpense);
    }
    setState(() {
      if (draft.title.isNotEmpty) _titleController.text = draft.title;
      _amountController.text = formatMoneyInputValue(draft.amount);
      _saveError = null;
      _quickCategorized = true;
      _groupId = _matchingCategory(draft.category);
      final previousGroups = widget.learningEntries
          .where((entry) =>
              entry.houseId == widget.house.id &&
              entry.groupId != null &&
              entry.isIncome == draft.isIncome &&
              normalizeCardOwner(entry.title) ==
                  normalizeCardOwner(draft.title) &&
              _groups.any(
                  (group) => group.id == entry.groupId && group.kind == _type))
          .map((entry) => entry.groupId!)
          .toSet();
      if (previousGroups.length == 1) _groupId = previousGroups.single;
      if (widget.guidedDraft != null) _groupId = widget.guidedGroupId;
      _newSuggestedCategory = _groupId == null && widget.onVinciSaved == null
          ? draft.category
          : null;
      if (_groupId == null &&
          draft.category != null &&
          widget.guidedDraft == null &&
          widget.onVinciSaved != null) {
        _phraseError =
            'Sugestão: ${draft.category}. Selecione uma categoria da casa ou salve sem categoria.';
      }
      _assistantDraft = widget.guidedDraft != null ||
          widget.initialPhrase != null ||
          draft.isIncome ||
          draft.dueDay != null ||
          draft.dueToday ||
          draft.recurring ||
          draft.installmentCount != null ||
          draft.splitEqually;
      _splitEqually = draft.splitEqually;
      _isRecurring =
          draft.recurring && !_isCard && draft.installmentCount == null;
      if (draft.isIncome) _status = EntryStatus.paid;
      if (draft.hasPurchaseDate) {
        final today = DateTime.now();
        final date = DateTime(
            today.year, today.month, today.day + draft.purchaseDayOffset);
        _assistantMonth = monthStart(date);
        if (_isCard) _quickPurchaseDate = date;
      }
      if (draft.dueToday && !_isIncome) {
        final today = DateTime.now();
        _dueDate = DateTime(today.year, today.month, today.day);
      }
      if (draft.dueDay != null) {
        _dueDate = draft.dueDate(_assistantMonth ?? widget.month);
        if (_dueDate == null)
          _phraseError =
              'Esse dia não existe neste mês. Escolha a data de vencimento.';
      }
      if (widget.guidedDueDate != null) _dueDate = widget.guidedDueDate;
      final count = draft.installmentCount;
      if (count != null && !draft.isIncome) {
        final cents = (draft.amount * 100).round();
        final perMonth = draft.perInstallment ? cents : cents ~/ count;
        if (perMonth > 0) {
          _draftAmountCents = perMonth;
          _draftInstallments = count;
          _penniesRemainder = draft.perInstallment ? 0 : cents % count;
          _installmentCountController.text = '$count';
          _amountController.text = formatMoneyInputValue(perMonth / 100);
          _isInstallmentPlan = true;
        } else {
          _phraseError = 'Confira o valor e o número de parcelas.';
        }
      }
      if (draft.needsReview)
        _phraseError =
            'A frase tem detalhes conflitantes. Confira o meio de pagamento, o vencimento e as parcelas.';
    });
    if (_assistantDraft) {
      _loadAssistantMembers();
      return;
    }
    if (draft.title.isEmpty ||
        _isRecurring ||
        _isInstallmentPlan ||
        _dueDate != null ||
        _notesController.text.trim().isNotEmpty) return;

    await _reviewQuickExpense(draft);
  }

  Future<void> _fillFromPhrase() async {
    if (_readingPhrase || _saving) return;
    final text = _quickPhrase.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _readingPhrase = true;
      _phraseError = null;
      _canAskAssistant = false;
    });
    await _cardsReady;
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    final draft = QuickEntry.parse(text, cards: _cards);
    setState(() {
      _readingPhrase = false;
      if (draft == null) {
        if (widget.initialPhrase != null) _assistantDraft = true;
        _phraseError = QuickEntry.describesInvoicePayment(text)
            ? 'Para marcar uma fatura como paga, abra a fatura na aba Cartões.'
            : 'Escreva uma despesa com um valor. Ex.: gastei 50 reais no mercado.';
      }
    });
    if (draft == null) {
      if (widget.initialPhrase != null &&
          !QuickEntry.describesInvoicePayment(text)) {
        // Preserve the description for manual completion; ambiguous amounts stay empty.
        _titleController.text = text.replaceAll(RegExp(r'\s+'), ' ');
        _canAskAssistant = HouseAssistantFallback.enabled;
        final suggestion = QuickEntry.suggestCategory(text);
        _groupId = _matchingCategory(suggestion);
        _newSuggestedCategory =
            _groupId == null && widget.onVinciSaved == null ? suggestion : null;
        _phraseError =
            'Confira o nome e informe o valor. Não consegui identificar um valor único na frase.';
        setState(() {});
        _loadAssistantMembers();
      }
      return;
    }
    _quickPhrase.clear();
    await _applyQuickDraft(draft);
  }

  Future<void> _askAssistant() async {
    if (_readingPhrase || _saving) return;
    final phrase = _quickPhrase.text.trim();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Interpretar com IA?'),
        content: const Text(
            'Somente esta frase será enviada à OpenAI para montar uma sugestão. Confira o texto e evite incluir dados pessoais.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Enviar frase')),
        ],
      ),
    );
    if (!mounted || accepted != true) return;
    setState(() => _readingPhrase = true);
    QuickEntry? draft;
    var reachedLimit = false;
    try {
      final result =
          await HouseAssistantFallback().suggest(widget.house.id, phrase);
      if (result != null) draft = QuickEntry.parse(result, cards: _cards);
    } on HouseAssistantDailyLimit {
      reachedLimit = true;
    } catch (_) {
      // Continue with the editable local draft if the service is unavailable.
    }
    if (!mounted) return;
    setState(() {
      _readingPhrase = false;
      _canAskAssistant = false;
      _phraseError = reachedLimit
          ? HouseAssistantDailyLimit.message
          : draft == null
              ? 'Não consegui montar uma sugestão. Complete os campos antes de salvar.'
              : 'Confira a sugestão da IA antes de salvar.';
    });
    if (draft != null) await _applyQuickDraft(draft);
  }

  Future<void> _loadAssistantMembers() async {
    try {
      final members = await MemberService()
          .getMembers(widget.house.id)
          .timeout(const Duration(seconds: 5));
      if (mounted)
        setState(() =>
            _members = members.where((m) => m.status == 'active').toList());
    } catch (_) {
      // The launch may still be attributed to its author by the database.
    }
  }

  String? _matchingCategory(String? suggestion) =>
      matchQuickCategory(_groups, _type, suggestion);

  Future<void> _reviewQuickExpense(QuickEntry draft) async {
    final cards = _cards.where((card) => card.isActive).toList();
    final categories =
        _groups.where((group) => group.kind == EntryType.expense).toList();
    var selectedCard = _cardId;
    const suggestedId = 'new-suggested-category';
    var selectedGroup = _newSuggestedCategory == null ? _groupId : suggestedId;
    var payment = draft.payment;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final cycle = _quickCycle(selectedCard);
          final needsCard = payment == QuickPayment.credit;
          return AlertDialog(
            scrollable: true,
            title: const Text('Despesa pronta'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(draft.title,
                    style: Theme.of(context).textTheme.titleLarge),
                Text(money(draft.amount),
                    style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 8),
                if (_isCard && _quickPurchaseDate != null)
                  TextButton.icon(
                    onPressed: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: _quickPurchaseDate!,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                      );
                      if (date != null && mounted && context.mounted) {
                        update(() => _quickPurchaseDate = date);
                      }
                    },
                    icon: const Icon(Icons.event_rounded),
                    label: Text('Compra em ${dateLabel(_quickPurchaseDate)}'),
                  )
                else
                  Text(monthLabel(widget.month)),
                const SizedBox(height: 12),
                if (draft.payment == QuickPayment.unspecified)
                  DropdownButtonFormField<QuickPayment>(
                    initialValue:
                        payment == QuickPayment.unspecified ? null : payment,
                    decoration:
                        const InputDecoration(labelText: 'Como você pagou?'),
                    items: const [
                      DropdownMenuItem(
                          value: QuickPayment.credit,
                          child: Text('Cartão de crédito')),
                      DropdownMenuItem(
                          value: QuickPayment.immediate,
                          child: Text('Pix, débito ou dinheiro')),
                    ],
                    onChanged: (choice) {
                      if (choice == null) return;
                      _setQuickPayment(choice, draft);
                      update(() {
                        payment = choice;
                        selectedCard = _cardId;
                      });
                    },
                  ),
                if (needsCard && cards.isNotEmpty)
                  DropdownButtonFormField<String>(
                    key: ValueKey(_cardPickerRevision),
                    initialValue: selectedCard,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Qual cartão?'),
                    items: [
                      for (final card in cards)
                        DropdownMenuItem(
                          value: card.id,
                          child: Text(_entryCardDisplayName(card)),
                        ),
                    ],
                    onChanged: (id) => update(() => selectedCard = id),
                  )
                else if (needsCard)
                  Text(_cardHelp)
                else if (payment == QuickPayment.immediate &&
                    draft.payment != QuickPayment.unspecified)
                  const Text('Despesa paga'),
                if (categories.isNotEmpty || _newSuggestedCategory != null) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedGroup ?? '',
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Categoria',
                      helperText:
                          selectedGroup == null && draft.category != null
                              ? 'Sugestão: ${draft.category}'
                              : null,
                    ),
                    items: [
                      const DropdownMenuItem(
                          value: '', child: Text('Sem categoria')),
                      if (_newSuggestedCategory case final suggestion?)
                        DropdownMenuItem(
                            value: suggestedId, child: Text(suggestion)),
                      for (final group in categories)
                        DropdownMenuItem(
                            value: group.id, child: Text(group.name)),
                    ],
                    onChanged: (id) =>
                        update(() => selectedGroup = id == '' ? null : id),
                  ),
                ],
                if (needsCard && selectedCard != null) ...[
                  const SizedBox(height: 12),
                  Text('Fatura de ${monthLabel(cycle?.month ?? widget.month)}'),
                  Text(cycle == null
                      ? 'Confira o mês. O cartão está sem as datas de fechamento e vencimento completas.'
                      : 'Fecha em ${dateLabel(cycle.closing)} · Vence em ${dateLabel(cycle.due)}'),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Editar detalhes'),
              ),
              FilledButton(
                onPressed: payment == QuickPayment.unspecified ||
                        (needsCard && selectedCard == null)
                    ? null
                    : () => Navigator.of(context).pop(true),
                child: const Text('Registrar despesa'),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted) return;
    if (confirmed != null) {
      setState(() {
        _groupId = selectedGroup == suggestedId ? null : selectedGroup;
        if (selectedGroup != suggestedId) _newSuggestedCategory = null;
        if (_isCard) {
          _cardId = selectedCard;
          _cardPickerRevision++;
        }
      });
    }
    if (confirmed != true) return;
    await _save();
  }

  void _setQuickPayment(QuickPayment payment, QuickEntry draft) {
    _changeMode(payment == QuickPayment.credit
        ? EntryMode.cardInvoice
        : EntryMode.fixedExpense);
    setState(() {
      _groupId = _matchingCategory(draft.category);
      _newSuggestedCategory = _groupId == null ? draft.category : null;
      if (payment == QuickPayment.credit) {
        final today = DateTime.now();
        _quickPurchaseDate = DateTime(
            today.year, today.month, today.day + draft.purchaseDayOffset);
        _quickCredit = true;
        _quickCardMatches = draft.matchingCardIds;
        _quickCardNeedsChoice = draft.unnamedCatalogCard;
        _cardId = null;
        _cardPickerRevision++;
        _suggestOwnCard();
      } else {
        _status = EntryStatus.paid;
      }
    });
  }

  CardBillingCycle? _quickCycle(String? cardId) {
    final date = _quickPurchaseDate;
    if (!_isCard || date == null || cardId == null) return null;
    for (final card in _cards) {
      if (card.id == cardId) return CardBillingCycle.forPurchase(card, date);
    }
    return null;
  }

  @override
  void dispose() {
    _formScroll.dispose();
    _quickPhrase.dispose();
    _titleController.dispose();
    _amountController.dispose();
    _notesController.dispose();
    _installmentCountController.dispose();
    super.dispose();
  }

  String _typeFromMode(String mode) =>
      mode == EntryMode.income ? EntryType.income : EntryType.expense;

  String _defaultStatusForMode(String mode) {
    return mode == EntryMode.income ? EntryStatus.paid : EntryStatus.pending;
  }

  String _statusTitle() {
    if (_isIncome) {
      if (_status != EntryStatus.paid)
        return 'Entrada prevista, ainda não recebida';
      return _incomeToGoal
          ? 'Entrada recebida e enviada ao porquinho'
          : 'Entrada recebida automaticamente';
    }

    if (_status == EntryStatus.paid) return 'Já está marcado como pago';
    return widget.entry == null ? 'Vai entrar como pendente' : 'Está pendente';
  }

  String _statusSubtitle() {
    if (_isIncome) {
      if (_status != EntryStatus.paid)
        return 'Confirme o recebimento para incluir o valor no saldo realizado e no porquinho.';
      return _incomeToGoal
          ? 'O valor entra como recebido e também alimenta o porquinho escolhido.'
          : 'Entradas entram como dinheiro recebido.';
    }

    if (_status == EntryStatus.paid) {
      return 'Para desfazer, marque como pendente na lista do mês.';
    }
    return 'Depois é só marcar como pago quando quitar.';
  }

  String? _defaultGroupId(String type, String mode) {
    final needles = {
      EntryMode.income: ['entrada', 'receita'],
      EntryMode.cardInvoice: ['cart'],
      EntryMode.financing: ['moto', 'carro', 'financi'],
      EntryMode.goalContribution: ['porquinho', 'meta'],
      EntryMode.fixedExpense: ['casa', 'despesa', 'gasto', 'conta'],
    };

    final modeNeedles = needles[mode] ?? const <String>[];
    for (final needle in modeNeedles) {
      final found = _groups
          .where((g) => g.kind == type && g.name.toLowerCase().contains(needle))
          .toList();
      if (found.isNotEmpty) return found.first.id;
    }

    final byKind = _groups.where((group) => group.kind == type).toList();
    return byKind.isEmpty ? null : byKind.first.id;
  }

  String? _resolvedGroupId() {
    if (_choosesCategory) return _groupId;
    return _defaultGroupId(_type, _mode);
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? _quickCycle(_cardId)?.due ?? widget.month,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );

    if (date != null) setState(() => _dueDate = date);
  }

  Future<void> _createTag() async {
    final controller = TextEditingController();

    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Nova tag'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Nome da tag',
              hintText: 'Ex.: Casa, Moto, Mercado',
            ),
            onSubmitted: (_) =>
                Navigator.of(context).pop(controller.text.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(controller.text.trim()),
              child: const Text('Criar'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (name == null || name.trim().length < 2) return;

    setState(() => _saving = true);

    try {
      final created = await _service.createGroup(
        houseId: widget.house.id,
        name: name,
        kind: _type,
      );

      if (!mounted) return;

      setState(() {
        _groups = [..._groups, created];
        _groupId = created.id;
      });
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não consegui criar a tag. Talvez ela já exista.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _nameError(String? value) =>
      value == null || value.trim().isEmpty ? 'Informe o nome.' : null;

  String? _amountError(String? value) {
    final raw = value?.trim() ?? '';
    if (raw.isEmpty) return 'Informe o valor.';
    final amount = tryParseMoney(raw);
    if (amount == null) return 'Use números e até duas casas decimais.';
    if (amount <= 0) return 'O valor precisa ser maior que zero.';
    if (amount > 9999999999.99) return 'O valor ultrapassa o limite permitido.';
    return null;
  }

  int _installmentRemainder(int count, double amount) =>
      _draftInstallments == count && _draftAmountCents == (amount * 100).round()
          ? _penniesRemainder
          : 0;

  Future<void> _save() async {
    if (_saving) return;
    // Fields can be unmounted by the scrolling form when Save is visible.
    setState(() => _submitted = true);
    if (_nameError(_titleController.text) != null ||
        _amountError(_amountController.text) != null) {
      if (_formScroll.hasClients) {
        _formScroll.animateTo(0,
            duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    if (_isCard && _cardId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Crie ou selecione um cartão antes de salvar.'),
        ),
      );
      return;
    }

    if ((_isGoal || _incomeToGoal) && _goalId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Crie ou selecione um porquinho antes de salvar.'),
        ),
      );
      return;
    }

    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      final suggested = _newSuggestedCategory;
      if (suggested != null && _groupId == null && _choosesCategory) {
        final groups = await _service.getGroups(widget.house.id);
        if (!mounted) return;
        _groups = groups;
        final existing = _matchingCategory(suggested);
        if (existing != null) {
          _groupId = existing;
        } else if (EntryService.assistantBackendEnabled) {
          final id = await _service.ensureAssistantExpenseGroup(
              widget.house.id, suggested);
          if (!mounted) return;
          if (id != null) _groups = await _service.getGroups(widget.house.id);
          if (!mounted) return;
          _groupId = id;
        } else if (widget.house.isAdmin) {
          final created = await _service.createGroup(
            houseId: widget.house.id,
            name: suggested,
            kind: _type,
          );
          if (!mounted) return;
          _groups = [..._groups, created];
          _groupId = created.id;
        }
        if (_groupId == null) {
          setState(() => _saveError =
              'A categoria "$suggested" está indisponível. Escolha outra ou selecione Sem categoria para salvar.');
          return;
        }
        setState(() => _newSuggestedCategory = null);
      }
      final amount = parseMoney(_amountController.text);
      final entryTitle = _titleController.text.trim();
      final cycle = _quickCycle(_cardId);
      final month = cycle?.month ?? _assistantMonth ?? widget.month;
      final quickDate = _isCard ? _quickPurchaseDate : null;
      final notes = [
        _notesController.text.trim(),
        if (quickDate != null) 'Compra em ${dateLabel(quickDate)}',
        if (_splitEqually && !_isIncome)
          'Divisão combinada: metade para cada pessoa.',
      ].where((line) => line.isNotEmpty).join('\n');
      String? recurrenceMessage;
      final capture = widget.onVinciSaved;
      final receipts = <EntryWriteReceipt>[];

      if (_isInstallmentPlan && (_usesTag || _isCard) && widget.entry == null) {
        final installmentCount =
            int.tryParse(_installmentCountController.text) ?? 0;
        while (_installmentRequestIds.length < installmentCount) {
          _installmentRequestIds.add(
            _installmentRequestIds.isEmpty ? _requestId : newRequestId(),
          );
        }
        await _service.createInstallments(
          requestIds: _installmentRequestIds.take(installmentCount).toList(),
          houseId: widget.house.id,
          groupId: _resolvedGroupId(),
          title: entryTitle,
          installmentAmount: amount,
          count: installmentCount,
          competenceMonth: month,
          dueDate: _dueDate ?? cycle?.due,
          notes: notes,
          mode: _mode,
          cardId: _isCard ? _cardId : null,
          responsible: _responsible,
          remainderCents: _installmentRemainder(installmentCount, amount),
          onCreated: capture == null ? null : receipts.addAll,
        );
      } else {
        await _service.upsertEntry(
          requestId: _requestId,
          id: widget.entry?.id,
          houseId: widget.house.id,
          groupId: _resolvedGroupId(),
          title: entryTitle,
          amount: amount,
          type: _type,
          status: _status,
          competenceMonth: month,
          dueDate: _dueDate ?? cycle?.due,
          responsible: _responsible,
          notes: notes,
          isRecurring: _isRecurring,
          mode: _mode,
          cardId: _isCard ? _cardId : null,
          goalId: (_isGoal || _incomeToGoal) ? _goalId : null,
          onCreated: capture == null ? null : receipts.addAll,
        );
      }

      // The database synchronizes the linked deposit in the same transaction.

      if (capture == null &&
          _isRecurring &&
          !_isCard &&
          !_isInstallmentPlan &&
          (widget.entry == null || widget.entry?.isRecurring == false) &&
          _status != EntryStatus.ignored &&
          _status != EntryStatus.canceled) {
        final target = monthLabel(nextMonth(month));
        try {
          final added = await _service
              .generateNextMonth(
                houseId: widget.house.id,
                currentMonth: month,
                sourceEntryId: widget.entry?.id ?? _requestId,
              )
              .timeout(const Duration(seconds: 8));
          recurrenceMessage = added > 0
              ? 'Lançamento salvo. A recorrência já aparece em $target.'
              : 'Lançamento salvo. Confira a recorrência em Mês → $target.';
        } catch (_) {
          recurrenceMessage =
              'Lançamento salvo. Não consegui confirmar a cópia em $target. Confira em Mês antes de copiar.';
        }
      }

      if (!mounted) return;
      capture?.call(receipts);
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            recurrenceMessage ??
                (cycle != null
                    ? 'Compra registrada na fatura de ${monthLabel(cycle.month)}.'
                    : widget.entry == null
                        ? 'Lançamento salvo.'
                        : 'Alterações salvas.'),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      // O aviso fica fixo acima do botão (não some como um SnackBar nem
      // fica escondido atrás do teclado) até a próxima tentativa.
      // Lançamentos usam um id gerado no aparelho (request id): repetir o
      // envio atualiza o mesmo registro em vez de criar outro.
      setState(() => _saveError = saveErrorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final entry = widget.entry;
    if (entry == null || _saving) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final deleted = await confirmEntryDeletion(context, entry, _service);
      if (deleted == null || !mounted) return;
      Navigator.of(context).pop(true);
      messenger.showSnackBar(SnackBar(
        content: Text(deleted == 1
            ? 'Lançamento excluído.'
            : '$deleted parcelas excluídas.'),
      ));
    } catch (error) {
      if (mounted)
        setState(
            () => _saveError = 'Não foi excluído. ${friendlyError(error)}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _changeMode(String mode) {
    setState(() {
      _mode = mode;
      _type = _typeFromMode(mode);
      _incomeDestination = 'home';
      _newSuggestedCategory = null;
      if (mode != EntryMode.fixedExpense && mode != EntryMode.cardInvoice)
        _isInstallmentPlan = false;
      if (widget.entry == null) {
        _status = _defaultStatusForMode(mode);
      }
      _groupId = _defaultGroupId(_type, mode);
      if (mode == EntryMode.cardInvoice && _cards.isNotEmpty && !_quickCredit)
        _cardId ??= _cards.first.id;
      if (mode == EntryMode.goalContribution && _goals.isNotEmpty)
        _goalId ??= _goals.first.id;
    });
  }

  @override
  Widget build(BuildContext context) {
    final filteredGroups =
        _groups.where((group) => group.kind == _type).toList();
    final quickCycle = _quickCycle(_cardId);
    final visibleMonth = quickCycle?.month ?? _assistantMonth ?? widget.month;
    final shareCents = (parseMoney(_amountController.text) * 100).round();
    final half = shareCents ~/ 2;

    if (_choosesCategory &&
        _groupId != null &&
        !filteredGroups.any((group) => group.id == _groupId)) {
      _groupId = filteredGroups.isEmpty ? null : filteredGroups.first.id;
    }

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: Text(widget.entry == null ? 'Novo' : 'Editar'),
        actions: [
          if (widget.entry != null)
            IconButton(
              onPressed: _saving ? null : _delete,
              tooltip: 'Excluir lançamento',
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: Form(
            key: _formKey,
            child: ListView(
              controller: _formScroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
              children: [
                Text(
                  widget.initialPhrase != null
                      ? 'Revise o lançamento'
                      : _modeLocked
                          ? _lockedTitle()
                          : 'O que você vai lançar?',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.initialPhrase != null
                      ? 'Confira os detalhes antes de salvar.'
                      : _modeLocked
                          ? 'Esse lançamento já está na área certa. Preencha só o necessário.'
                          : 'Escolha o tipo, informe valor e detalhes.',
                  style: TextStyle(
                    color: OriaTheme.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),

                if (_canAskAssistant)
                  TextButton.icon(
                      onPressed: _readingPhrase ? null : _askAssistant,
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: const Text('Tentar interpretar com IA')),
                if (widget.entry?.canReclassify == true)
                  TextButton.icon(
                    onPressed: _saving
                        ? null
                        : () async {
                            final target = _type != _typeFromMode(_mode)
                                ? _mode
                                : _isIncome
                                    ? EntryMode.fixedExpense
                                    : EntryMode.income;
                            final label = target == EntryMode.income
                                ? 'entrada'
                                : 'saída';
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: Text('Classificar como $label?'),
                                content: const Text(
                                    'O valor muda de lado no saldo e nos relatórios ao salvar. Confira a categoria antes de confirmar.'),
                                actions: [
                                  TextButton(
                                      onPressed: () => Navigator.pop(context),
                                      child: const Text('Cancelar')),
                                  FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      child: const Text('Alterar tipo')),
                                ],
                              ),
                            );
                            if (mounted && confirm == true) _changeMode(target);
                          },
                    icon: const Icon(Icons.swap_horiz),
                    label: const Text('Corrigir tipo do lançamento'),
                  ),
                if (widget.initialPhrase != null && _phraseError != null)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(_phraseError!)),
                if (!_modeLocked && widget.initialPhrase == null) ...[
                  TextField(
                    controller: _quickPhrase,
                    enabled: !_readingPhrase && !_saving,
                    maxLength: 180,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _fillFromPhrase(),
                    onChanged: (_) {
                      if (_phraseError != null)
                        setState(() => _phraseError = null);
                    },
                    decoration: InputDecoration(
                      labelText: 'Descreva a compra (opcional)',
                      hintText: 'Ex.: R\$ 50 de gasolina no Inter',
                      counterText: '',
                      errorText: _phraseError,
                      errorMaxLines: 3,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed:
                          _readingPhrase || _saving ? null : _fillFromPhrase,
                      child: Text(_readingPhrase
                          ? 'Conferindo…'
                          : 'Preencher pela frase'),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                if (_modeLocked)
                  _LockedModeInfo(mode: _mode)
                else
                  _ModePicker(
                      selected: _mode,
                      onSelected: _changeMode,
                      includeGoals: widget.onVinciSaved == null),

                const SizedBox(height: 18),

                TextFormField(
                  controller: _titleController,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  forceErrorText:
                      _submitted ? _nameError(_titleController.text) : null,
                  onChanged: _submitted ? (_) => setState(() {}) : null,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: _isCard ? 'Nome da compra' : 'Nome',
                    hintText:
                        _isCard ? 'Ex.: Mercado ou streaming' : _hintForMode(),
                    helperText: _isCard
                        ? 'A compra aparecerá com este nome na fatura e no Mês.'
                        : null,
                    prefixIcon: const Icon(Icons.edit_rounded),
                  ),
                  validator: _nameError,
                ),
                const SizedBox(height: 12),

                TextFormField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  textInputAction: TextInputAction.next,
                  forceErrorText:
                      _submitted ? _amountError(_amountController.text) : null,
                  onChanged: _submitted || _isInstallmentPlan || _assistantDraft
                      ? (_) => setState(() {})
                      : null,
                  decoration: InputDecoration(
                    labelText:
                        _isInstallmentPlan ? 'Valor de cada parcela' : 'Valor',
                    helperText: _isInstallmentPlan
                        ? 'Esse valor será lançado em cada mês.'
                        : null,
                    prefixText: 'R\$ ',
                    prefixIcon: const Icon(Icons.payments_rounded),
                  ),
                  validator: _amountError,
                ),
                const SizedBox(height: 12),

                if (_isIncome) ...[
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Já recebi este valor'),
                    value: _status == EntryStatus.paid,
                    onChanged: _saving
                        ? null
                        : (received) => setState(
                              () => _status = received
                                  ? EntryStatus.paid
                                  : EntryStatus.pending,
                            ),
                  ),
                  if (widget.onVinciSaved == null)
                    _IncomeDestinationPicker(
                      selected: _incomeDestination,
                      onSelected: (value) => setState(() {
                        _incomeDestination = value;
                        if (value == 'goal' && _goals.isNotEmpty)
                          _goalId ??= _goals.first.id;
                      }),
                    ),
                  const SizedBox(height: 12),
                ],

                if (_choosesCategory) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          initialValue: _groupId ?? '',
                          decoration: InputDecoration(
                            labelText: _isIncome ? 'Categoria' : 'Tag',
                            helperText: _newSuggestedCategory != null
                                ? 'Categoria ao salvar: $_newSuggestedCategory'
                                : _isIncome
                                    ? 'Ex.: Salário, Vale alimentação, Extra'
                                    : 'Ex.: Casa, Moto/Carro, Mercado',
                            prefixIcon: const Icon(Icons.sell_rounded),
                          ),
                          items: [
                            DropdownMenuItem(
                                value: '',
                                child: Text(
                                    _newSuggestedCategory ?? 'Sem categoria')),
                            if (_newSuggestedCategory != null)
                              const DropdownMenuItem(
                                  value: 'skip-suggestion',
                                  child: Text('Sem categoria')),
                            for (final group in filteredGroups)
                              DropdownMenuItem(
                                  value: group.id, child: Text(group.name)),
                          ],
                          key: ValueKey((_groupId, _newSuggestedCategory)),
                          onChanged: (value) => setState(() {
                            _groupId = value == '' || value == 'skip-suggestion'
                                ? null
                                : value;
                            if (value != '') _newSuggestedCategory = null;
                          }),
                        ),
                      ),
                      if (widget.onVinciSaved == null)
                        const SizedBox(width: 10),
                      if (widget.onVinciSaved == null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: IconButton.filledTonal(
                            onPressed: _saving ? null : _createTag,
                            icon: const Icon(Icons.add_rounded),
                            tooltip:
                                _isIncome ? 'Criar categoria' : 'Criar tag',
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],

                if (_isCard) ...[
                  DropdownButtonFormField<String?>(
                    key: ValueKey(_cardPickerRevision),
                    initialValue: _cardId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Cartão lançado',
                      helperText: _cardHelp,
                      helperMaxLines: 2,
                      prefixIcon: const OriaIcon(OriaGlyph.cards),
                    ),
                    items: _cards
                        .where((card) => !_quickCredit || card.isActive)
                        .map(
                          (card) => DropdownMenuItem<String?>(
                            value: card.id,
                            child: Text(_entryCardDisplayName(card)),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setState(() => _cardId = value),
                  ),
                  if (_quickCycle(_cardId) case final cycle?)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Fatura de ${monthLabel(cycle.month)} · Vence em ${dateLabel(cycle.due)}',
                      ),
                    ),
                  const SizedBox(height: 12),
                ],

                if (_isGoal || _incomeToGoal) ...[
                  DropdownButtonFormField<String?>(
                    initialValue: _goalId,
                    decoration: InputDecoration(
                      labelText: _incomeToGoal
                          ? 'Enviar para qual porquinho?'
                          : 'Porquinho',
                      helperText: _incomeToGoal
                          ? 'O valor também será somado ao porquinho'
                          : 'Esse lançamento já entra como porquinho',
                      prefixIcon: const OriaIcon(OriaGlyph.reserve),
                    ),
                    items: _goals
                        .map(
                          (goal) => DropdownMenuItem<String?>(
                            value: goal.id,
                            child: Text(goal.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setState(() => _goalId = value),
                  ),
                  const SizedBox(height: 12),
                ],

                _StatusInfo(
                  title: _statusTitle(),
                  subtitle: _statusSubtitle(),
                  positive: _isIncome || _status == EntryStatus.paid,
                ),
                const SizedBox(height: 12),

                if (_assistantDraft) ...[
                  DropdownButtonFormField<String>(
                    initialValue: null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Responsável'),
                    hint: const Text('Quem está lançando'),
                    items: [
                      const DropdownMenuItem(
                          value: '', child: Text('Quem está lançando')),
                      for (final member in _members)
                        DropdownMenuItem(
                          value: member.userId,
                          child: Text(member.fullName?.trim().isNotEmpty == true
                              ? member.fullName!
                              : member.userId == _auth.currentUser?.id
                                  ? 'Você'
                                  : 'Membro ${_members.indexOf(member) + 1}'),
                        ),
                    ],
                    onChanged: (id) => setState(() {
                      final index =
                          _members.indexWhere((member) => member.userId == id);
                      _responsible = index < 0
                          ? null
                          : _members[index].fullName?.trim().isNotEmpty == true
                              ? _members[index].fullName
                              : 'Membro ${index + 1}';
                    }),
                  ),
                  if (!_isIncome)
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Dividir ao meio'),
                      subtitle: Text(_splitEqually
                          ? '${money(half / 100)} e ${money((shareCents - half) / 100)}${_isInstallmentPlan ? ' por parcela' : ''}. Total contado uma vez.'
                          : 'Opcional. Divide entre duas pessoas.'),
                      value: _splitEqually,
                      onChanged: (value) =>
                          setState(() => _splitEqually = value),
                    ),
                ] else
                  _UserInfo(label: _currentUserLabel),
                const SizedBox(height: 12),

                Card(
                  child: ListTile(
                    leading: const Icon(Icons.event_rounded),
                    title: const Text('Data de vencimento'),
                    subtitle: Text(dateLabel(_dueDate ?? quickCycle?.due)),
                    trailing: TextButton(
                      onPressed: _pickDate,
                      child: const Text('Escolher'),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    quickCycle != null
                        ? 'A compra entra na fatura de ${monthLabel(quickCycle.month)}. A data acima é o vencimento.'
                        : _dueDate != null &&
                                (_dueDate!.year != widget.month.year ||
                                    _dueDate!.month != widget.month.month)
                            ? 'Este lançamento ficará em ${monthLabel(visibleMonth)}. A data escolhida muda apenas o vencimento.'
                            : 'O lançamento fica em ${monthLabel(visibleMonth)}; a data acima é o vencimento.',
                    style: TextStyle(
                      color: OriaTheme.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                TextField(
                  controller: _notesController,
                  minLines: _isCard ? 4 : 2,
                  maxLines: _isCard ? 8 : 4,
                  decoration: InputDecoration(
                    labelText: _isCard ? 'Detalhes da fatura' : 'Observação',
                    hintText: _isCard
                        ? 'Opcional. Ex.:\nFutebol - R\$ 100,00\nAcademia - R\$ 100,00\nMercado - R\$ 250,00'
                        : 'Opcional',
                    prefixIcon: const Icon(Icons.notes_rounded),
                  ),
                ),
                const SizedBox(height: 12),

                // Compras no cartão e parcelas não são copiadas automaticamente.
                // (a fatura soma só o próprio mês): a opção não aparece.
                if (!_isCard)
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Repetir todo mês'),
                    subtitle: Text(!_isRecurring
                        ? 'Este lançamento fica somente neste mês.'
                        : widget.onVinciSaved != null
                            ? 'Este lançamento entra na lista de recorrências da casa.'
                            : 'Ao salvar, confira a recorrência em ${monthLabel(nextMonth(visibleMonth))}.'),
                    value: _isRecurring,
                    onChanged: (value) => setState(() {
                      _isRecurring = value;
                      if (value) _isInstallmentPlan = false;
                    }),
                  ),
                if ((_usesTag || (_isCard && _assistantDraft)) &&
                    widget.entry == null) ...[
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Parcelar esta compra'),
                    subtitle: Text(_isCard
                        ? 'Uma parcela em cada fatura.'
                        : 'Uma parcela em cada mês.'),
                    secondary: const Icon(Icons.format_list_numbered_rounded),
                    value: _isInstallmentPlan,
                    onChanged: (value) => setState(() {
                      _isInstallmentPlan = value;
                      if (value) _isRecurring = false;
                    }),
                  ),
                  if (_isInstallmentPlan) ...[
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _installmentCountController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Número de parcelas',
                        hintText: 'Ex.: 10',
                        prefixIcon: Icon(Icons.numbers_rounded),
                        helperText: 'De 2 a 60 parcelas, contando este mês.',
                      ),
                      validator: (value) {
                        final count = int.tryParse(value ?? '');
                        if (count == null || count < 2 || count > 60) {
                          return 'Informe de 2 a 60 parcelas.';
                        }
                        return null;
                      },
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Builder(
                      builder: (context) {
                        final count = int.tryParse(
                          _installmentCountController.text,
                        );
                        if (count == null || count < 2 || count > 60) {
                          return const SizedBox.shrink();
                        }
                        final installmentAmount = parseMoney(
                          _amountController.text,
                        );
                        final remainder =
                            _installmentRemainder(count, installmentAmount);
                        return Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: OriaTheme.blue.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            '$count parcelas a partir de ${money(installmentAmount)}. '
                            'Total: ${money(installmentAmount * count + remainder / 100)}. '
                            'A primeira entra em ${monthLabel(visibleMonth)}.'
                            '${remainder > 0 ? ' Os centavos restantes são distribuídos nas primeiras parcelas.' : ''}',
                            style: TextStyle(
                              color: OriaTheme.text,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      },
                    ),
                    if (int.tryParse(_installmentCountController.text)
                        case final count?)
                      if (count >= 2 && count <= 60)
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: const Text('Meses das parcelas'),
                          children: [
                            for (var index = 0; index < count; index++)
                              ListTile(
                                  dense: true,
                                  title: Text(
                                      '${index + 1}. ${monthLabel(DateTime(visibleMonth.year, visibleMonth.month + index))}')),
                          ],
                        ),
                  ],
                ],
                const SizedBox(height: 18),
                if (_saveError != null) ...[
                  FormErrorBanner(message: _saveError!),
                  const SizedBox(height: 12),
                ],
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Salvando...' : 'Salvar'),
                ),
                const SizedBox(height: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _lockedTitle() {
    switch (_mode) {
      case EntryMode.income:
        return widget.entry == null ? 'Nova entrada' : 'Editar entrada';
      case EntryMode.cardInvoice:
        return widget.entry == null
            ? 'Nova compra no cartão'
            : 'Editar compra no cartão';
      case EntryMode.goalContribution:
        return widget.entry == null ? 'Novo aporte' : 'Editar aporte';
      default:
        return widget.entry == null ? 'Nova despesa' : 'Editar despesa';
    }
  }

  String _hintForMode() {
    switch (_mode) {
      case EntryMode.income:
        return 'Ex.: Salário, extra, décimo';
      case EntryMode.cardInvoice:
        return 'Ex.: Mercado, combustível, farmácia';
      case EntryMode.goalContribution:
        return 'Ex.: Aporte do mês';
      default:
        return 'Ex.: Luz, internet, aluguel';
    }
  }
}

class _LockedModeInfo extends StatelessWidget {
  final String mode;

  const _LockedModeInfo({required this.mode});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OriaTheme.blueFill,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          OriaIcon(EntryMode.icon(mode), color: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _label(mode),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _label(String mode) {
    switch (mode) {
      case EntryMode.fixedExpense:
        return 'Contas';
      default:
        return EntryMode.label(mode);
    }
  }
}

class _UserInfo extends StatelessWidget {
  final String label;

  const _UserInfo({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.person_rounded, color: OriaTheme.blue),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Lançado por $label',
              style: TextStyle(
                color: OriaTheme.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IncomeDestinationPicker extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelected;

  const _IncomeDestinationPicker({
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Destino da entrada',
          style: TextStyle(
            color: OriaTheme.muted,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              selected: selected == 'home',
              showCheckmark: false,
              avatar: Icon(
                Icons.home_rounded,
                size: 18,
                color: selected == 'home' ? Colors.white : OriaTheme.blue,
              ),
              label: const Text('Saldo da casa'),
              onSelected: (_) => onSelected('home'),
              selectedColor: OriaTheme.blueFill,
              backgroundColor: OriaTheme.surfaceAlt,
              side: BorderSide.none,
              labelStyle: TextStyle(
                color: selected == 'home' ? Colors.white : OriaTheme.blueDark,
                fontWeight: FontWeight.w800,
              ),
            ),
            ChoiceChip(
              selected: selected == 'goal',
              showCheckmark: false,
              avatar: OriaIcon(
                OriaGlyph.reserve,
                size: 18,
                color: selected == 'goal' ? Colors.white : OriaTheme.blue,
              ),
              label: const Text('Porquinho'),
              onSelected: (_) => onSelected('goal'),
              selectedColor: OriaTheme.blueFill,
              backgroundColor: OriaTheme.surfaceAlt,
              side: BorderSide.none,
              labelStyle: TextStyle(
                color: selected == 'goal' ? Colors.white : OriaTheme.blueDark,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatusInfo extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool positive;

  const _StatusInfo({
    required this.title,
    required this.subtitle,
    required this.positive,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: positive ? OriaTheme.successSoft : OriaTheme.surfaceAlt,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: positive ? OriaTheme.successBorder : OriaTheme.cardBorder,
        ),
      ),
      child: Row(
        children: [
          Icon(
            positive ? Icons.check_circle_rounded : Icons.schedule_rounded,
            color: positive ? OriaTheme.success : OriaTheme.blue,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: OriaTheme.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: OriaTheme.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ModePicker extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelected;

  final bool includeGoals;

  const _ModePicker(
      {required this.selected,
      required this.onSelected,
      required this.includeGoals});

  @override
  Widget build(BuildContext context) {
    final modes = [
      EntryMode.income,
      EntryMode.fixedExpense,
      EntryMode.cardInvoice,
      if (includeGoals) EntryMode.goalContribution,
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: modes.map((mode) {
        final isSelected = selected == mode;
        return ChoiceChip(
          selected: isSelected,
          showCheckmark: false,
          avatar: OriaIcon(
            EntryMode.icon(mode),
            size: 18,
            color: isSelected ? Colors.white : OriaTheme.blue,
          ),
          label: Text(EntryMode.label(mode)),
          onSelected: (_) => onSelected(mode),
          selectedColor: OriaTheme.blueFill,
          labelStyle: TextStyle(
            color: isSelected ? Colors.white : OriaTheme.blueDark,
            fontWeight: FontWeight.w800,
          ),
          side: BorderSide.none,
          backgroundColor: OriaTheme.surfaceAlt,
        );
      }).toList(),
    );
  }
}
